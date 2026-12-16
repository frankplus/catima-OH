import { describe, expect, it } from '@ohos/hypium';
import { LoyaltyCard } from '../../../main/ets/model/LoyaltyCard';
import {
  CardGroupLink, CatimaData, catimaCsv, parseCatimaCsv, parseVersion
} from '../../../main/ets/model/importexport/CatimaCsv';
import { parseFidmeCsv } from '../../../main/ets/model/importexport/FidmeFormat';
import { ImportError } from '../../../main/ets/model/importexport/ImportError';
import { bigDecimalString, javaDoubleString, parseJavaInt } from '../../../main/ets/model/importexport/JavaValues';
import { parseVoucherVault } from '../../../main/ets/model/importexport/VoucherVaultFormat';

const HEADER = '_id,store,note,validfrom,expiry,balance,balancetype,cardid,barcodeid,barcodetype,barcodeencoding,' +
  'headercolor,starstatus,lastused,archive\r\n';

// The text Catima's CatimaExporter writes for these values (rows checked against Apache Commons CSV).
const EXPECTED_EXPORT = '2\r\n\r\n_id\r\n"Group, one"\r\n\r\n' + HEADER +
  '5,"Store, ""Quoted""","Line1\nLine2\n\nafter",1700000000000,,12.50,EUR,"#123"," 456",QR_CODE,UTF-8,' +
  '-14642227,1,1700000123,1\r\n' +
  '6,Plain,,,,0,,abc,,,ISO-8859-1,,0,0,0\r\n' +
  '\r\ncardId,groupId\r\n5,"Group, one"\r\n';

function fullCard(): LoyaltyCard {
  const c = new LoyaltyCard();
  c.id = 5;
  c.store = 'Store, "Quoted"';
  c.note = 'Line1\nLine2\n\nafter';
  c.validFrom = 1700000000000;
  c.balance = '12.50';
  c.balanceType = 'EUR';
  c.cardId = '#123';
  c.barcodeId = ' 456';
  c.barcodeType = 'QR_CODE';
  c.barcodeEncoding = 'UTF-8';
  c.headerColor = 0xFF2093CD;
  c.starStatus = 1;
  c.lastUsed = 1700000123;
  c.archiveStatus = 1;
  return c;
}

function plainCard(): LoyaltyCard {
  const c = new LoyaltyCard();
  c.id = 6;
  c.store = 'Plain';
  c.cardId = 'abc';
  return c;
}

function parseKind(text: string): string {
  try {
    parseCatimaCsv(text);
  } catch (e) {
    return e instanceof ImportError ? (e as ImportError).kind : 'other';
  }
  return 'none';
}

export default function catimaCsvTest() {
  describe('CatimaCsv', () => {
    it('exportsAsCatima', 0, () => {
      const text = catimaCsv(['Group, one'], [fullCard(), plainCard()], [new CardGroupLink(5, 'Group, one')]);
      expect(text).assertEqual(EXPECTED_EXPORT);
    })

    it('exportThenParseGivesTheCardsBack', 0, () => {
      const data: CatimaData = parseCatimaCsv(EXPECTED_EXPORT);
      expect(data.groups.length).assertEqual(1);
      expect(data.groups[0]).assertEqual('Group, one');
      expect(data.cards.length).assertEqual(2);
      const c = data.cards[0];
      expect(c.id).assertEqual(5);
      expect(c.store).assertEqual('Store, "Quoted"');
      expect(c.note).assertEqual('Line1\nLine2\n\nafter');
      expect(c.validFrom).assertEqual(1700000000000);
      expect(c.expiry).assertNull();
      expect(c.balance).assertEqual('12.50');
      expect(c.balanceType).assertEqual('EUR');
      expect(c.cardId).assertEqual('#123');
      expect(c.barcodeId).assertEqual(' 456');
      expect(c.barcodeType).assertEqual('QR_CODE');
      expect(c.barcodeEncoding).assertEqual('UTF-8');
      expect(c.headerColor).assertEqual(-14642227);
      expect(c.starStatus).assertEqual(1);
      expect(c.lastUsed).assertEqual(1700000123);
      expect(c.archiveStatus).assertEqual(1);
      const p = data.cards[1];
      expect(p.barcodeId).assertNull();
      expect(p.barcodeType).assertNull();
      expect(p.balanceType).assertNull();
      expect(p.headerColor).assertNull();
      expect(p.barcodeEncoding).assertEqual('ISO-8859-1');
      expect(data.cardGroups.length).assertEqual(1);
      expect(data.cardGroups[0].cardId).assertEqual(5);
      expect(data.cardGroups[0].groupId).assertEqual('Group, one');
    })

    it('readsVersion1WithDefaults', 0, () => {
      const v1 = '_id,store,cardid,note,barcodetype\r\n1,Shop,123,"two\r\nlines",EAN_13\r\n';
      expect(parseVersion(v1)).assertEqual(1);
      const data = parseCatimaCsv(v1);
      expect(data.cards.length).assertEqual(1);
      expect(data.cards[0].note).assertEqual('two\r\nlines');
      expect(data.cards[0].balance).assertEqual('0');
      expect(data.cards[0].starStatus).assertEqual(0);
      expect(data.cards[0].lastUsed).assertEqual(0);
      expect(data.cards[0].barcodeEncoding).assertEqual('ISO-8859-1');
      expect(data.groups.length).assertEqual(0);
    })

    it('version2TurnsCrlfInValuesIntoLf', 0, () => {
      const text = '2\r\n\r\n_id\r\n\r\n' + HEADER + '1,S,"a\r\nb",,,0,,1,,,,,0,0,0\r\n\r\ncardId,groupId\r\n';
      expect(parseCatimaCsv(text).cards[0].note).assertEqual('a\nb');
    })

    it('failsAsCatima', 0, () => {
      expect(parseKind('3\r\n')).assertEqual('format');
      expect(parseKind('_id,store,cardid\r\n1,,123\r\n')).assertEqual('format'); // no store
      expect(parseKind('_id,store,cardid,balancetype\r\n1,S,1,XYZ\r\n')).assertEqual('format');
      expect(parseKind('_id,store,cardid,barcodetype\r\n1,S,1,NOPE\r\n')).assertEqual('format');
      expect(parseKind(EXPECTED_EXPORT + '\r\n')).assertEqual('format'); // too many parts
      // a bad balance or star status falls back to the default
      const ok = parseCatimaCsv('_id,store,cardid,balance,starstatus\r\n1,S,1,abc,7\r\n').cards[0];
      expect(ok.balance).assertEqual('0');
      expect(ok.starStatus).assertEqual(0);
    })

    it('javaValues', 0, () => {
      expect(bigDecimalString('+05.10')).assertEqual('5.10');
      expect(bigDecimalString('-0.00')).assertEqual('0.00');
      expect(bigDecimalString('.5')).assertEqual('0.5');
      expect(bigDecimalString('1E3')).assertEqual('1E+3');
      expect(bigDecimalString('1.0E7')).assertEqual('1.0E+7');
      expect(bigDecimalString('12e-2')).assertEqual('0.12');
      expect(bigDecimalString('0.0000001')).assertEqual('1E-7');
      expect(bigDecimalString('abc')).assertNull();
      expect(bigDecimalString('')).assertNull();
      expect(javaDoubleString(15)).assertEqual('15.0');
      expect(javaDoubleString(3.5)).assertEqual('3.5');
      expect(javaDoubleString(1e7)).assertEqual('1.0E7');
      expect(parseJavaInt('2147483648')).assertNull();
      expect(parseJavaInt('-12')).assertEqual(-12);
      expect(parseJavaInt('1.5')).assertNull();
    })

    it('readsFidme', 0, () => {
      const text = 'Retailer;Program;Added At;Reference;Firstname;Lastname\r\n' +
        'Carrefour;Carte Pass;2021-01-01 10:00:00 UTC;12345;John;Doe\r\n' +
        'Auchan;;;;;\r\n';
      const cards = parseFidmeCsv(text, 1000);
      expect(cards.length).assertEqual(1);
      expect(cards[0].store).assertEqual('Carrefour');
      expect(cards[0].cardId).assertEqual('12345');
      expect(cards[0].note).assertEqual('Carte Pass\n2021-01-01 10:00:00 UTC\nJohn Doe');
      expect(cards[0].barcodeType).assertNull();
      expect(cards[0].headerColor !== null).assertTrue();
      expect(cards[0].lastUsed).assertEqual(1000);
      expect(cards[0].id).assertEqual(-1);
    })

    it('readsVoucherVault', 0, () => {
      const json = '[{"id":"1","description":"Clothes Store","code":"123456","codeType":"CODE128",\n' +
        '"expires":"2021-03-26T00:00:00.000","removeOnceExpired":true,"balanceMilliunits":15000,"color":"GREY"},\n' +
        '{"description":"Department Store","code":"26846363","codeType":"TEXT","expires":null,"balance":3.5,' +
        '"color":"BLUE"}]';
      const cards = parseVoucherVault(json, 1000);
      expect(cards.length).assertEqual(2);
      expect(cards[0].store).assertEqual('Clothes Store');
      expect(cards[0].expiry).assertEqual(1616716800000);
      expect(cards[0].balance).assertEqual('15.0');
      expect(cards[0].balanceType).assertEqual('USD');
      expect(cards[0].barcodeType).assertEqual('CODE_128');
      expect(cards[0].headerColor).assertEqual(-7829368);
      expect(cards[1].expiry).assertNull();
      expect(cards[1].balance).assertEqual('3.5');
      expect(cards[1].barcodeType).assertNull();
      expect(cards[1].headerColor).assertEqual(-16776961);
      let kind = 'none';
      try {
        parseVoucherVault('[{"description":"x","code":"1","codeType":"AZTEC","color":"RED"}]', 0);
      } catch (e) {
        kind = (e as ImportError).kind;
      }
      expect(kind).assertEqual('format');
    })
  })
}
