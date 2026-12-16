// What a caught failure says, for the log: the code and message of a BusinessError or an Error (JSON.stringify
// of an Error gives "{}", since its message is not an own enumerable field).
import { BusinessError } from '@kit.BasicServicesKit';

export function errText(e: Object): string {
  const err = e as BusinessError;
  const code = err.code !== undefined ? `${err.code} ` : '';
  return `${code}${err.message ?? JSON.stringify(e)}`;
}
