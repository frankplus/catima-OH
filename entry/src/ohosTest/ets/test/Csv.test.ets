import { describe, expect, it } from '@ohos/hypium';
import { CsvRecord, csvRecord, parseCsv, parseCsvWithHeader, readLines } from '../../../main/ets/model/importexport/Csv';
import { ImportError } from '../../../main/ets/model/importexport/ImportError';

function csvError(text: string): string {
  try {
    parseCsv(text, ',');
  } catch (e) {
    return e instanceof ImportError ? (e as ImportError).kind : 'other';
  }
  return 'none';
}

// Expected texts were printed by Apache Commons CSV (CSVFormat.RFC4180) on the same values.
export default function csvTest() {
  describe('Csv', () => {
    it('printsAsCommonsCsv', 0, () => {
      expect(csvRecord(['2'])).assertEqual('2\r\n');
      expect(csvRecord(['Group, one'])).assertEqual('"Group, one"\r\n');
      expect(csvRecord(['5', 'Store, "Quoted"', 'Line1\nLine2\n\nafter', '#123', ' 456', 'QR_CODE']))
        .assertEqual('5,"Store, ""Quoted""","Line1\nLine2\n\nafter","#123"," 456",QR_CODE\r\n');
      expect(csvRecord(['6', 'Plain', '', null, 'abc', null, '0'])).assertEqual('6,Plain,,,abc,,0\r\n');
      expect(csvRecord(['', 'x', 'trail ', '!bang', 'a\rb'])).assertEqual('"",x,"trail ","!bang","a\rb"\r\n');
      expect(csvRecord(['-14642227', '12.50'])).assertEqual('-14642227,12.50\r\n');
    })

    it('parsesQuotesAndNewlines', 0, () => {
      const rows = parseCsv('a,"b ""q"", c","line1\r\nline2"\r\n,\r\nlast', ',');
      expect(rows.length).assertEqual(3);
      expect(rows[0].length).assertEqual(3);
      expect(rows[0][1]).assertEqual('b "q", c');
      expect(rows[0][2]).assertEqual('line1\r\nline2');
      expect(rows[1].length).assertEqual(2);
      expect(rows[1][0]).assertEqual('');
      expect(rows[2][0]).assertEqual('last');
    })

    it('keepsEmptyLinesAndEndsCleanly', 0, () => {
      const rows = parseCsv('a\n\nb\n', ',');
      expect(rows.length).assertEqual(3);
      expect(rows[1].length).assertEqual(1);
      expect(rows[1][0]).assertEqual('');
      expect(parseCsv('a,', ',')[0].length).assertEqual(2);
      expect(parseCsv('', ',').length).assertEqual(0);
    })

    it('roundTripsQuotesNewlinesAndDelimiters', 0, () => {
      const values: string[] = ['plain', 'with,comma', 'with "quote"', 'multi\nline\r\nCRLF', '', ' lead', '#hash'];
      const text = csvRecord(values) + csvRecord(['x', 'y']);
      const rows = parseCsv(text, ',');
      expect(rows.length).assertEqual(2);
      for (let i = 0; i < values.length; i++) {
        expect(rows[0][i]).assertEqual(values[i]);
      }
      expect(rows[1][1]).assertEqual('y');
    })

    it('rejectsBadQuoting', 0, () => {
      expect(csvError('"unterminated')).assertEqual('format');
      expect(csvError('"a"b,c')).assertEqual('format');
      expect(csvError('"a"  ,c')).assertEqual('none');
      expect(csvError('a"b,c')).assertEqual('none');
    })

    it('readsByHeader', 0, () => {
      const recs: CsvRecord[] = parseCsvWithHeader('k;v\r\n1;one\r\n2\r\n', ';');
      expect(recs.length).assertEqual(2);
      expect(recs[0].get('v')).assertEqual('one');
      expect(recs[0].isMapped('w')).assertFalse();
      let kind = 'none';
      try {
        recs[1].get('v');
      } catch (e) {
        kind = (e as ImportError).kind;
      }
      expect(kind).assertEqual('format');
    })

    it('splitsLinesAsBufferedReader', 0, () => {
      const lines = readLines('a\r\nb\rc\n\nd');
      expect(lines.join('|')).assertEqual('a|b|c||d');
      expect(readLines('x\r\n').length).assertEqual(1);
    })
  })
}
