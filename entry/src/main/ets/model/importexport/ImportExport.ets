// Import and export of the card database, as Catima's ImportExportActivity offers them.
//
// Usage from a screen (fd: a file the system document picker opened; the screen closes it):
//   try {
//     await exportTo(ctx, file.fd, password);                 // '' for an unencrypted backup
//     await importFrom(ctx, file.fd, DataFormat.Catima, password);
//   } catch (e) {
//     if (e instanceof ImportError) {
//       switch ((e as ImportError).kind) {
//         case 'password':    ... ask for the password, then call importFrom again
//         case 'badPassword': ... Catima's "wrong password" message, ask again
//         default:            ... Catima's import/export failed message
//       }
//     }
//   }
// Catima's "Loyalty Card Keychain" import option reads its file with DataFormat.Catima.
// A failed import leaves the cards, groups and pictures as they were.
import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { errText } from '../../common/Log';
import { CardDb } from '../CardDb';
import { exportCatima, importCatima } from './CatimaFormat';
import { readAllFd, writeAllFd } from './FileBytes';
import { importFidme } from './FidmeFormat';
import { ImportError } from './ImportError';
import { ImportJournal } from './ImportJournal';
import { importVoucherVault } from './VoucherVaultFormat';

export { ImportError, ImportErrorKind } from './ImportError';

const TAG = 'ImportExport';

export enum DataFormat {
  Catima,
  Fidme,
  VoucherVault
}

function asImportError(e: Error, fallback: 'format' | 'io'): ImportError {
  return e instanceof ImportError ? e as ImportError : new ImportError(fallback, e.message ?? String(e));
}

/** The Catima backup of the whole database: a zip, AES-256 encrypted when the password is not empty. */
export async function exportBytes(ctx: common.Context, password: string): Promise<Uint8Array> {
  try {
    return await exportCatima(ctx, CardDb.getInstance(), password);
  } catch (e) {
    hilog.error(0x0001, TAG, 'export failed: %{public}s', errText(e));
    throw asImportError(e as Error, 'io');
  }
}

/** Writes the Catima backup into the file; throws ImportError 'io' when it cannot. */
export async function exportTo(ctx: common.Context, fd: number, password: string): Promise<void> {
  const bytes = await exportBytes(ctx, password);
  try {
    fs.truncateSync(fd, 0);
  } catch (e) {
    // a provider's file may refuse truncation; it was opened empty for a new document
    hilog.warn(0x0001, TAG, 'truncate failed: %{public}s', errText(e));
  }
  try {
    writeAllFd(fd, bytes);
  } catch (e) {
    hilog.error(0x0001, TAG, 'write failed: %{public}s', errText(e));
    throw new ImportError('io', (e as Error).message ?? 'write failed');
  }
}

/** Imports the bytes of a file of this format; on failure undoes what it wrote and throws ImportError. */
export async function importBytes(ctx: common.Context, bytes: Uint8Array, format: DataFormat,
  password: string): Promise<void> {
  const db = CardDb.getInstance();
  const journal = new ImportJournal();
  try {
    switch (format) {
      case DataFormat.Catima:
        await importCatima(ctx, db, bytes, password, journal);
        break;
      case DataFormat.Fidme:
        await importFidme(db, bytes, password, journal);
        break;
      default:
        await importVoucherVault(db, bytes, journal);
        break;
    }
  } catch (e) {
    hilog.error(0x0001, TAG, 'import failed: %{public}s', errText(e));
    await journal.rollback(ctx, db);
    throw asImportError(e as Error, 'io');
  }
}

/** Reads the file and imports it (see importBytes). */
export async function importFrom(ctx: common.Context, fd: number, format: DataFormat,
  password: string): Promise<void> {
  let bytes: Uint8Array;
  try {
    bytes = readAllFd(fd);
  } catch (e) {
    hilog.error(0x0001, TAG, 'read failed: %{public}s', errText(e));
    throw new ImportError('io', (e as Error).message ?? 'read failed');
  }
  await importBytes(ctx, bytes, format, password);
}
