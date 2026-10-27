// Preparation is read-only by default. --activate is a separate, user-approved step.
import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import * as fs from 'node:fs/promises';

process.umask(0o077);
const self = fileURLToPath(import.meta.url);
const root = resolve(dirname(self), '..');
const args = process.argv.slice(2);
const locked = args.includes('--locked');
const activate = args.includes('--activate');
const publicArgs = args.filter(value => value !== '--locked');
const directoryArg = publicArgs.find(value => !value.startsWith('--'));
if (!directoryArg || publicArgs.some(value => value.startsWith('--') && value !== '--activate') || publicArgs.filter(value => !value.startsWith('--')).length !== 1) {
  throw new Error('Uso: node scripts/activate-box.mjs carpeta-conversion [--activate]');
}
const directory = resolve(directoryArg);
if (!locked) {
  await fs.mkdir(join(root, '.local'), { recursive: true, mode: 0o700 });
  const child = spawnSync('flock', ['-n', join(root, '.local/persistence.lock'), process.execPath, self, ...publicArgs, '--locked'], { stdio: 'inherit' });
  if (child.error) throw child.error;
  process.exit(child.status ?? 1);
}
const hash = bytes => createHash('sha256').update(bytes).digest('hex');
const snapshotPath = join(root, 'elm-stuff/lamdera/.lamdera-bem-dev');
const report = JSON.parse(await fs.readFile(join(directory, 'comparison.json'), 'utf8'));
if (report.status !== 'prepared-not-activated' || !Object.values(report.checks).every(value => value === true)) {
  throw new Error('La conversión no tiene todas las comprobaciones aprobadas.');
}
for (const entry of await fs.readdir('/proc')) {
  if (!/^\d+$/.test(entry)) continue;
  let argv;
  let cwd;
  try {
    argv = (await fs.readFile(`/proc/${entry}/cmdline`, 'utf8')).split('\0');
    cwd = await fs.realpath(`/proc/${entry}/cwd`);
  } catch { continue; }
  if (argv[1] === 'live' && (cwd === root || cwd.startsWith(`${root}/`)) && /(?:^|\/)lamdera$/.test(argv[0])) {
    throw new Error(`Lamdera sigue ejecutándose en el proyecto (PID ${entry}). Ciérralo normalmente.`);
  }
}
const original = await fs.readFile(snapshotPath);
const preserved = await fs.readFile(join(directory, 'snapshot.original'));
const candidate = await fs.readFile(join(directory, 'snapshot.converted'));
if (hash(original) !== report.sha256.originalSnapshot || !original.equals(preserved) || hash(candidate) !== report.sha256.convertedSnapshot) {
  throw new Error('El original o la copia cambiaron. Prepara una conversión nueva; no se modificaron datos.');
}
const modelNames = ['elm.json', 'src/Types.elm', 'src/Domain.elm', 'src/Evergreen/Migrate/V3.elm'];
for (const name of modelNames) {
  if (hash(await fs.readFile(join(root, name))) !== report.modelSha256[name]) {
    throw new Error(`El modelo cambió (${name}). Prepara una conversión nueva.`);
  }
}
if (!activate) {
  console.log(JSON.stringify({ status: 'ready-for-approval', directory, counts: report.counts, originalUnchanged: true, activationExecuted: false }, null, 2));
  process.exit(0);
}
const stamp = new Date().toISOString().replace(/[:.]/g, '-');
const backup = join(root, '.local', `box-activation-${stamp}`);
await fs.mkdir(backup, { mode: 0o700 });
await fs.writeFile(join(backup, 'snapshot.before'), original, { flag: 'wx', mode: 0o600 });
const archive = spawnSync('tar', ['-czf', join(backup, 'code-current.tar.gz'), 'src', 'scripts', 'public', 'elm.json', 'package.json', 'package-lock.json', 'head.html', 'tailwind.config.js', 'README.md', '.gitignore'], { cwd: root, encoding: 'utf8' });
if (archive.error || archive.status !== 0) throw new Error('No se pudo preservar el código actual; no se modificó el snapshot.');
const marker = join(root, '.local/box-schema-v1');
const markerBefore = await fs.readFile(marker).catch(error => { if (error.code === 'ENOENT') return null; throw error; });
if (markerBefore) await fs.writeFile(join(backup, 'schema-marker.before'), markerBefore);
const stage = `${snapshotPath}.box-${stamp}`;
await fs.writeFile(stage, candidate, { flag: 'wx', mode: 0o600 });
// Recheck immediately before the atomic replacement; the shared lock remains held.
if (!original.equals(await fs.readFile(snapshotPath))) {
  await fs.unlink(stage);
  throw new Error('El snapshot cambió durante la preparación. No se reemplazó.');
}
await fs.rename(stage, snapshotPath);
await fs.writeFile(marker, '', { mode: 0o600 });
await fs.writeFile(join(backup, 'activation.json'), JSON.stringify({ conversion: directory, originalSha256: hash(original), convertedSha256: hash(candidate), schemaMarkerExisted: markerBefore !== null }, null, 2));
console.log(JSON.stringify({ status: 'activated-not-started', backup, serverStarted: false }, null, 2));
