import { createReadStream } from 'node:fs';
import { readFile, stat } from 'node:fs/promises';
import type { IncomingMessage, ServerResponse } from 'node:http';
import { extname, join, normalize, sep } from 'node:path';
import { promisify } from 'node:util';
import { gzip } from 'node:zlib';

const TYPES: Record<string, string> = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript',
  '.json': 'application/json',
  '.wasm': 'application/wasm',
  '.pck': 'application/octet-stream',
  '.png': 'image/png',
  '.ico': 'image/x-icon',
  '.svg': 'image/svg+xml',
};
const COMPRESSED = new Set(['.html', '.js', '.json', '.wasm', '.pck', '.svg']);

const compress = promisify(gzip);

/** Serves the exported web build. The 38 MB engine shrinks to about 10 MB. */
export class WebBuild {
  readonly #root: string;
  readonly #gzipped = new Map<string, { etag: string; body: Promise<Buffer> }>();

  constructor(root: string) {
    this.#root = normalize(root);
  }

  async handle(request: IncomingMessage, response: ServerResponse) {
    if (request.method !== 'GET' && request.method !== 'HEAD') return void response.writeHead(405).end();
    const file = this.#resolve(request.url ?? '/');
    const info = file ? await stat(file).catch(() => null) : null;
    if (!file || !info?.isFile()) {
      const hint = request.url === '/' ? 'No web build yet. See "Export the web build" in README.md.' : 'Not found';
      return void response.writeHead(404, { 'content-type': 'text/plain' }).end(hint);
    }

    const extension = extname(file);
    const etag = `"${info.size.toString(36)}-${Math.trunc(info.mtimeMs).toString(36)}"`;
    // no-cache still allows caching, but asks first, so updates show up at once.
    response.setHeader('cache-control', 'no-cache');
    response.setHeader('etag', etag);
    response.setHeader('vary', 'accept-encoding');
    response.setHeader('x-content-type-options', 'nosniff');
    response.setHeader('content-type', TYPES[extension] ?? 'application/octet-stream');
    if (request.headers['if-none-match'] === etag) return void response.writeHead(304).end();

    if (COMPRESSED.has(extension) && /\bgzip\b/.test(String(request.headers['accept-encoding'] ?? ''))) {
      const body = await this.#gzip(file, etag);
      response.writeHead(200, { 'content-encoding': 'gzip', 'content-length': body.length });
      return void response.end(request.method === 'HEAD' ? undefined : body);
    }
    response.writeHead(200, { 'content-length': info.size });
    if (request.method === 'HEAD') return void response.end();
    createReadStream(file)
      .on('error', () => response.destroy())
      .pipe(response);
  }

  #resolve(url: string): string | null {
    try {
      const path = decodeURIComponent(new URL(url, 'http://localhost').pathname);
      const file = join(this.#root, path.endsWith('/') ? `${path}index.html` : path);
      return file.startsWith(this.#root + sep) && !file.includes('\0') ? file : null;
    } catch {
      return null;
    }
  }

  #gzip(file: string, etag: string): Promise<Buffer> {
    const cached = this.#gzipped.get(file);
    if (cached?.etag === etag) return cached.body;
    const body = readFile(file).then((data) => compress(data));
    body.catch(() => this.#gzipped.delete(file));
    this.#gzipped.set(file, { etag, body });
    return body;
  }
}
