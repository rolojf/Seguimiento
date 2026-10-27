// Private, offline preparation only: never replace the application's live snapshot.
import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { dirname, join, resolve } from 'node:path';
import * as fs from 'node:fs/promises';

process.umask(0o077);
const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const args = process.argv.slice(2);
const options = new Map();
for (let index = 0; index < args.length; index += 2) {
  if (!['--snapshot', '--out'].includes(args[index]) || !args[index + 1] || options.has(args[index])) {
    throw new Error('Uso: node scripts/convert-box.mjs [--snapshot archivo] [--out carpeta-nueva]');
  }
  options.set(args[index], args[index + 1]);
}
const stamp = new Date().toISOString().replace(/[:.]/g, '-');
const source = resolve(options.get('--snapshot') ?? join(root, 'elm-stuff/lamdera/.lamdera-bem-dev'));
const destination = resolve(options.get('--out') ?? join(root, '.local', `box-conversion-${stamp}`));
const hash = bytes => createHash('sha256').update(bytes).digest('hex');
const original = await fs.readFile(source);
const snapshot = JSON.parse(original.toString('utf8'));
if (snapshot.t !== 'p' || typeof snapshot.b !== 'string' || !snapshot.b.length) {
  throw new Error('No es un snapshot de backend Lamdera. No se modificó el original.');
}
const sourceBytes = Buffer.from(snapshot.b, 'base64');
if (sourceBytes.toString('base64') !== snapshot.b) throw new Error('Base64 inválido.');
await fs.mkdir(dirname(destination), { recursive: true, mode: 0o700 });
await fs.mkdir(destination, { mode: 0o700 }); // Existing output is never overwritten.
await fs.writeFile(join(destination, 'snapshot.original'), original, { flag: 'wx', mode: 0o600 });
const build = join(destination, 'build');
await fs.mkdir(build, { mode: 0o700 });
await fs.cp(join(root, 'src'), join(build, 'src'), { recursive: true });
await fs.copyFile(join(root, 'elm.json'), join(build, 'elm.json'));
await fs.copyFile(join(root, 'scripts/SnapshotBox.elm'), join(build, 'src/SnapshotBox.elm'));
const compile = spawnSync('lamdera', ['make', 'src/SnapshotBox.elm', '--output=convert.js'], {
  cwd: build,
  env: { ...process.env, ELM_HOME: process.env.ELM_HOME ?? join(root, 'node_modules/.cache/elm') },
  encoding: 'utf8',
});
await fs.writeFile(join(destination, 'compile.log'), `${compile.stdout ?? ''}${compile.stderr ?? ''}\n${JSON.stringify({status:compile.status, signal:compile.signal, error:compile.error?.message})}\n`);
if (compile.error || compile.status !== 0) throw new Error(`Falló la compilación. Revisa ${join(destination, 'compile.log')}`);
const require = createRequire(import.meta.url);
const { Elm } = require(join(build, 'convert.js'));
const app = Elm.SnapshotBox.init({ flags: Array.from(sourceBytes) });
const result = await new Promise((accept, reject) => {
  const timeout = setTimeout(() => reject(new Error('La conversión no respondió.')), 30000);
  app.ports.result.subscribe(value => { clearTimeout(timeout); accept(value); });
});
if (!result.ok) throw new Error(result.error);
const converted = Buffer.from(result.converted);
const checks = {
  allPriorFieldsEqual: result.before === result.after,
  countsEqual: JSON.stringify(result.beforeCounts) === JSON.stringify(result.counts),
  sourceBinaryRoundtrip: sourceBytes.equals(Buffer.from(result.sourceRoundtrip)),
  targetBinaryRoundtrip: converted.equals(Buffer.from(result.targetRoundtrip)),
  originalUnchanged: original.equals(await fs.readFile(source)),
  initialLocationOnBoard: true, // Enforced by the Elm worker before emitting a result.
};
if (Object.values(checks).some(value => !value)) {
  await fs.writeFile(join(destination, 'failed-checks.json'), JSON.stringify(checks, null, 2));
  throw new Error('Comparación fallida: no se emitió snapshot.converted.');
}
const candidate = Buffer.from(JSON.stringify({ ...snapshot, b: converted.toString('base64') }));
const report = {
  status: 'prepared-not-activated',
  source,
  checks,
  counts: { before: result.beforeCounts, after: result.counts },
  modelSha256: Object.fromEntries(await Promise.all(["elm.json", "src/Types.elm", "src/Domain.elm", "src/Evergreen/Migrate/V3.elm"].map(async name => [name, hash(await fs.readFile(join(root, name)))]))),
  ids: { opportunities: result.opportunityIds, pending: result.pendingIds, processes: result.processIds },
  sha256: {
    originalSnapshot: hash(original),
    convertedSnapshot: hash(candidate),
    allPriorFieldsBefore: hash(result.before),
    allPriorFieldsAfter: hash(result.after),
  },
};
await fs.writeFile(join(destination, 'snapshot.converted'), candidate, { flag: 'wx', mode: 0o600 });
await fs.writeFile(join(destination, 'comparison.json'), JSON.stringify(report, null, 2));
console.log(JSON.stringify({ directory: destination, status: report.status, checks, counts: report.counts }, null, 2));
