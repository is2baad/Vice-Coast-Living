// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Runs one line in a page of a VCL.exe that is open with a debugging port.   node tests/say.mjs PORT pages|studio "line"
import { App } from './drive.mjs';
const a = new App(); a.port = process.argv[2];
const p = process.argv[3] === 'studio' ? await a.studio() : await a.shell();
console.log(JSON.stringify(await p.run(process.argv[4]))); process.exit(0);
