import { writeFileSync } from 'node:fs';
import { walk } from '../test/movement-cases.ts';

writeFileSync(new URL('../../tests/movement_cases.json', import.meta.url), JSON.stringify(walk()));
console.log('Wrote tests/movement_cases.json');
