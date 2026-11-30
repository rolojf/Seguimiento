import { execFileSync } from 'node:child_process';
import { createHash, randomBytes, randomUUID } from 'node:crypto';
import { chmod, link, lstat, mkdir, readFile, rename, rm, stat, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const KEY_BYTES = 32;
const HASH_HEX_LENGTH = 64;
const DIRECTORY_MODE = 0o700;
const SECRET_FILE_MODE = 0o600;
const DEFAULT_ENV_MODE = 0o644;
const MODE = Object.freeze({ CREATE: 'create', REPLACE: 'replace', CLEAR: 'clear' });
const PROJECT_DIR = fileURLToPath(new URL('..', import.meta.url));

function assertDevBranch() {
  let branch = '';

  try {
    branch = execFileSync('git', ['rev-parse', '--abbrev-ref', 'HEAD'], {
      cwd: PROJECT_DIR,
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'pipe'],
    }).trim();
  } catch {
    throw new Error('No se pudo verificar la rama Git. Este script solo puede ejecutarse en un worktree de desarrollo.');
  }

  if (!branch || branch === 'main') {
    throw new Error('Operación bloqueada en la rama main. Ejecuta este script únicamente en el worktree de desarrollo.');
  }

  return branch;
}

function makeKey() {
  const key = randomBytes(KEY_BYTES).toString('base64url');
  const hash = createHash('sha256').update(key, 'utf8').digest('hex');

  return { key, hash };
}

function readEnvLiteral(source, name) {
  if (!source.includes(name)) return '';

  const declaration = new RegExp(`^${name}[ \\t]*=`);
  const definitions = source.split(/(?=^[a-z][A-Za-z0-9_]*[ \t]*[:=])/m)
    .filter((block) => declaration.test(block));
  const match = definitions.length === 1
    ? definitions[0].match(new RegExp(`^${name}[ \\t]*=\\s*"([a-f0-9]*)"\\s*$`))
    : null;

  if (!match || (match[1].length !== 0 && match[1].length !== HASH_HEX_LENGTH)) {
    throw new Error(`No se pudo leer ${name} de src/Env.elm. Revisa su declaración antes de continuar.`);
  }

  return match[1];
}

async function readCurrentEnv(envPath) {
  const source = await readFile(envPath, 'utf8');
  const fileStat = await stat(envPath);

  return {
    mode: fileStat.mode & 0o777 || DEFAULT_ENV_MODE,
    apiRead: readEnvLiteral(source, 'apiReadKeyHash'),
    apiWrite: readEnvLiteral(source, 'apiWriteKeyHash'),
    userOne: readEnvLiteral(source, 'userOneKeyHash'),
    userTwo: readEnvLiteral(source, 'userTwoKeyHash'),
  };
}

function envSource(hashes) {
  return `module Env exposing (apiReadKeyHash, apiWriteKeyHash, userOneKeyHash, userTwoKeyHash)


apiReadKeyHash : String
apiReadKeyHash =
    "${hashes.apiRead}"


apiWriteKeyHash : String
apiWriteKeyHash =
    "${hashes.apiWrite}"


userOneKeyHash : String
userOneKeyHash =
    "${hashes.userOne}"


userTwoKeyHash : String
userTwoKeyHash =
    "${hashes.userTwo}"
`;
}

async function pathExists(filePath) {
  try {
    await lstat(filePath);
    return true;
  } catch (error) {
    if (error.code === 'ENOENT') return false;
    throw error;
  }
}

async function assertNotSymlinkIfPresent(filePath) {
  try {
    const info = await lstat(filePath);
    if (info.isSymbolicLink()) {
      throw new Error(`La ruta ${filePath} es un enlace simbólico y se rechaza por seguridad.`);
    }
  } catch (error) {
    if (error.code === 'ENOENT') return;
    throw error;
  }
}

async function writeEnvFile(envPath, hashes, mode) {
  const suffix = randomUUID();
  const envTemp = join(PROJECT_DIR, 'src', `.Env-${suffix}.tmp`);

  try {
    await writeFile(envTemp, envSource(hashes), { flag: 'wx', mode });
    await chmod(envTemp, mode);
    await rename(envTemp, envPath);
  } finally {
    await rm(envTemp, { force: true }).catch(() => {});
  }
}

async function configure(mode) {
  assertDevBranch();

  const localDir = join(PROJECT_DIR, '.local');
  const readHeaderPath = join(localDir, 'api-read.header');
  const writeHeaderPath = join(localDir, 'api-write.header');
  const envPath = join(PROJECT_DIR, 'src', 'Env.elm');
  const current = await readCurrentEnv(envPath);

  if (mode === MODE.CLEAR) {
    await writeEnvFile(
      envPath,
      {
        apiRead: '',
        apiWrite: '',
        userOne: current.userOne,
        userTwo: current.userTwo,
      },
      current.mode,
    );

    return { envPath };
  }

  if (mode === MODE.CREATE) {
    const hasFiles = (await pathExists(readHeaderPath)) || (await pathExists(writeHeaderPath));
    const hasHashes = current.apiRead !== '' || current.apiWrite !== '';

    if (hasFiles || hasHashes) {
      throw new Error('Ya existen credenciales API locales o hashes en src/Env.elm. Usa --replace para regenerarlas.');
    }
  }

  await mkdir(localDir, { recursive: true, mode: DIRECTORY_MODE });

  const localStat = await lstat(localDir);
  if (!localStat.isDirectory() || localStat.isSymbolicLink()) {
    throw new Error('La ruta .local debe ser un directorio propio del proyecto.');
  }

  await chmod(localDir, DIRECTORY_MODE);
  await assertNotSymlinkIfPresent(readHeaderPath);
  await assertNotSymlinkIfPresent(writeHeaderPath);

  const readKey = makeKey();
  const writeKey = makeKey();
  const suffix = randomUUID();
  const readTemp = join(localDir, `.api-read-${suffix}.tmp`);
  const writeTemp = join(localDir, `.api-write-${suffix}.tmp`);

  try {
    await writeFile(readTemp, `Authorization: Bearer ${readKey.key}\n`, {
      flag: 'wx',
      mode: SECRET_FILE_MODE,
    });
    await chmod(readTemp, SECRET_FILE_MODE);

    await writeFile(writeTemp, `Authorization: Bearer ${writeKey.key}\n`, {
      flag: 'wx',
      mode: SECRET_FILE_MODE,
    });
    await chmod(writeTemp, SECRET_FILE_MODE);

    if (mode === MODE.REPLACE) {
      await rename(readTemp, readHeaderPath);
      await rename(writeTemp, writeHeaderPath);
    } else {
      await link(readTemp, readHeaderPath);
      await link(writeTemp, writeHeaderPath);
    }

    await writeEnvFile(
      envPath,
      {
        apiRead: readKey.hash,
        apiWrite: writeKey.hash,
        userOne: current.userOne,
        userTwo: current.userTwo,
      },
      current.mode,
    );

    return { readHeaderPath, writeHeaderPath, envPath };
  } finally {
    await Promise.allSettled([
      rm(readTemp, { force: true }),
      rm(writeTemp, { force: true }),
    ]);
  }
}

async function main() {
  const args = process.argv.slice(2);

  if (args.length === 1 && args[0] === '--help') {
    console.log(
      'Uso: node scripts/setup-dev-api.mjs [--replace | --clear | --help]\n'
        + 'Genera credenciales API desechables para el worktree de desarrollo (bloqueado en main).\n'
        + '  (sin opciones)  Crea .local/api-read.header y .local/api-write.header (modo 0600) y escribe sus hashes en src/Env.elm.\n'
        + '  --replace       Regenera las credenciales API locales y actualiza sus hashes en src/Env.elm.\n'
        + '  --clear         Deja apiReadKeyHash y apiWriteKeyHash vacíos en src/Env.elm conservando las claves de navegador.\n'
        + '  --help          Muestra esta ayuda.',
    );
    return;
  }

  let mode = MODE.CREATE;
  if (args.length === 1 && args[0] === '--replace') {
    mode = MODE.REPLACE;
  } else if (args.length === 1 && args[0] === '--clear') {
    mode = MODE.CLEAR;
  } else if (args.length > 0) {
    throw new Error('Opción desconocida. Usa --help.');
  }

  const result = await configure(mode);

  if (mode === MODE.CLEAR) {
    console.log(`Hashes API limpiados en: ${result.envPath}`);
  } else {
    console.log(
      `Credenciales API locales creadas:\n`
        + `- Lectura: ${result.readHeaderPath}\n`
        + `- Escritura: ${result.writeHeaderPath}\n`
        + `- Hashes: ${result.envPath}`,
    );
  }
}

main().catch((error) => {
  console.error(error.message || 'No se pudo completar la configuración de credenciales API locales.');
  process.exitCode = 1;
});
