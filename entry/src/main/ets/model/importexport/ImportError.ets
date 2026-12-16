// The one error type the import/export code throws, so a screen can map each kind to its own message:
//   'password'    the file is encrypted and no password was given (ask for one, as Catima does)
//   'badPassword' the password given does not open the file (Catima's ImportExportResultType.BadPassword)
//   'format'      the file is not a valid backup of the chosen format (Catima's GenericFailure)
//   'io'          the file or the database could not be read or written
export type ImportErrorKind = 'password' | 'badPassword' | 'format' | 'io';

export class ImportError extends Error {
  kind: ImportErrorKind;

  constructor(kind: ImportErrorKind, message: string) {
    super(message);
    this.name = 'ImportError';
    this.kind = kind;
  }
}

export function formatError(message: string): ImportError {
  return new ImportError('format', message);
}
