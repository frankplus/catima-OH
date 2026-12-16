// A link or file the app was opened with (a catima.app share link, a .pkpass), handed from the entry ability
// to the card list, which opens it. The ability may get it before the list exists: it is kept until taken.
type IncomingListener = (uri: string) => void;

export class IncomingBridge {
  private static pending: string = '';
  private static listener: IncomingListener | null = null;

  /** From the ability: deliver now if the list listens, else keep for it. */
  static offer(uri: string): void {
    if (uri.length === 0) {
      return;
    }
    if (IncomingBridge.listener !== null) {
      IncomingBridge.listener(uri);
    } else {
      IncomingBridge.pending = uri;
    }
  }

  /** From the card list: listen (null to stop); a URI kept so far is delivered at once. */
  static listen(l: IncomingListener | null): void {
    IncomingBridge.listener = l;
    if (l !== null && IncomingBridge.pending.length > 0) {
      const uri = IncomingBridge.pending;
      IncomingBridge.pending = '';
      l(uri);
    }
  }
}
