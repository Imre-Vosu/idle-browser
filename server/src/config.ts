import { readFileSync } from 'node:fs';

/** Rules shared with the Godot client. Both sides read the same file. */
export interface SharedConfig {
  protocol: number;
  tick_rate: number;
  units_per_pixel: number;
  step_units: number;
  foot_half_width: number;
  foot_height: number;
  zone_capacity: number;
  name_max_length: number;
  start_map: string;
  helmets: string[];
}

export const sharedDir = new URL('../../shared/', import.meta.url);

export const config: SharedConfig = JSON.parse(readFileSync(new URL('config.json', sharedDir), 'utf8'));
