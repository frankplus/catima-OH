// What the card screens pass each other when they push: the editor's parameter is JSON, the others a card id.

export interface EditParams {
  /** The card to edit; absent for a new card. */
  id?: number;
  /** A new card starts as a copy of this one. */
  duplicateOf?: number;
  /** A new card's card ID and barcode type, from the scanner or the barcode selector ('' : no barcode). */
  cardId?: string;
  barcodeType?: string;
  /** A new card filled from elsewhere (a share link, a .pkpass): LoyaltyCard.toJSON() of it. */
  card?: string;
  /** Pictures that come with that card: paths of image files in the cache directory, to start the draft with. */
  frontImage?: string;
  backImage?: string;
  iconImage?: string;
}

export function editParam(p: EditParams): string {
  return JSON.stringify(p);
}

export function parseEditParam(s: string | undefined | null): EditParams {
  if (s === undefined || s === null || s.length === 0) {
    return {};
  }
  try {
    return JSON.parse(s) as EditParams;
  } catch (e) {
    return {};
  }
}

/** Opens the editor for a new card read by the scanner or typed in, in place of the screens that led to it. */
export function openNewCard(stack: NavPathStack, cardId: string, barcodeType: string | null): void {
  stack.clear(false);
  stack.pushPathByName('CardEdit', editParam({ cardId: cardId, barcodeType: barcodeType ?? '' }));
}
