import { createHash, randomBytes } from 'node:crypto';
import { mkdirSync } from 'node:fs';
import { dirname } from 'node:path';
import { DatabaseSync, type StatementSync } from 'node:sqlite';

export interface Account {
  id: number;
  name: string;
  helmet: string;
  map: string;
  x: number;
  y: number;
  /** Unix milliseconds. Offline progress can be worked out from this. */
  lastSeenAt: number;
}

/** Append only. Each entry runs once, in order, on databases that lack it. */
const MIGRATIONS = [
  `CREATE TABLE players (
    id INTEGER PRIMARY KEY,
    token_hash TEXT NOT NULL UNIQUE,
    name TEXT NOT NULL,
    helmet TEXT NOT NULL,
    map TEXT NOT NULL,
    x INTEGER NOT NULL,
    y INTEGER NOT NULL,
    created_at INTEGER NOT NULL,
    last_seen_at INTEGER NOT NULL
  ) STRICT`,
];

const hash = (token: string) => createHash('sha256').update(token).digest('hex');

export class Db {
  readonly #db: DatabaseSync;
  readonly #find: StatementSync;
  readonly #insert: StatementSync;
  readonly #update: StatementSync;

  constructor(path: string) {
    if (path !== ':memory:') mkdirSync(dirname(path), { recursive: true });
    this.#db = new DatabaseSync(path);
    this.#db.exec('PRAGMA journal_mode = WAL; PRAGMA synchronous = NORMAL; PRAGMA busy_timeout = 2000;');
    this.#migrate();
    this.#find = this.#db.prepare(
      'SELECT id, name, helmet, map, x, y, last_seen_at AS lastSeenAt FROM players WHERE token_hash = ?',
    );
    this.#insert = this.#db.prepare(
      `INSERT INTO players (token_hash, name, helmet, map, x, y, created_at, last_seen_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
    );
    this.#update = this.#db.prepare(
      'UPDATE players SET name = ?, helmet = ?, map = ?, x = ?, y = ?, last_seen_at = ? WHERE id = ?',
    );
  }

  #migrate() {
    const { user_version } = this.#db.prepare('PRAGMA user_version').get() as { user_version: number };
    for (let v = user_version; v < MIGRATIONS.length; v++) {
      this.#transaction(() => this.#db.exec(`${MIGRATIONS[v]}; PRAGMA user_version = ${v + 1}`));
    }
  }

  #transaction(work: () => void) {
    this.#db.exec('BEGIN IMMEDIATE');
    try {
      work();
      this.#db.exec('COMMIT');
    } catch (error) {
      this.#db.exec('ROLLBACK');
      throw error;
    }
  }

  findByToken(token: string): Account | null {
    const row = this.#find.get(hash(token));
    return row ? ({ ...row } as unknown as Account) : null;
  }

  /** The token is the only key to the account. Only its hash is stored. */
  create(details: Omit<Account, 'id' | 'lastSeenAt'>): { account: Account; token: string } {
    const token = randomBytes(32).toString('base64url');
    const now = Date.now();
    const { name, helmet, map, x, y } = details;
    const { lastInsertRowid } = this.#insert.run(hash(token), name, helmet, map, x, y, now, now);
    return { account: { ...details, id: Number(lastInsertRowid), lastSeenAt: now }, token };
  }

  save(accounts: Iterable<Account>) {
    this.#transaction(() => {
      for (const a of accounts) this.#update.run(a.name, a.helmet, a.map, a.x, a.y, a.lastSeenAt, a.id);
    });
  }

  close() {
    this.#db.close();
  }
}
