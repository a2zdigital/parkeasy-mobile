import 'package:app/core/scanning/plate_reader.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PlateNumbers', () {
    test('normalises case, spaces, hyphens and dots', () {
      expect(PlateNumbers.normalise(' ka-01 ab.1234 '), 'KA01AB1234');
    });

    test('accepts the state and Bharat series', () {
      for (final number in [
        'KA01AB1234',
        'DL3CAB1234',
        'MH12A1',
        'TN091234',
        '22BH1234AB',
        '22BH1234A',
      ]) {
        expect(PlateNumbers.isValid(number), isTrue, reason: number);
      }
      for (final number in ['KA', 'K101AB1234', '22BH1234IO', 'KA01AB12345']) {
        expect(PlateNumbers.isValid(number), isFalse, reason: number);
      }
    });

    test('reads O as 0 and I as 1 only where a digit belongs', () {
      expect(PlateNumbers.fix('KA O1 AB 12I4'), 'KA01AB1214');
      expect(PlateNumbers.fix('KA 01 AB 1O34'), 'KA01AB1034');
      expect(PlateNumbers.fix('2Z BH 1234 AB'), isNull);
      expect(PlateNumbers.fix('22 BH I234 AB'), '22BH1234AB');
      // The letters stay letters.
      expect(PlateNumbers.fix('DL 3C OB 1234'), 'DL3COB1234');
    });

    test('drops the IND printed on high-security plates', () {
      expect(PlateNumbers.fix('IND KA 01 AB 1234'), 'KA01AB1234');
    });

    test('finds plates in recognised text, two-line plates included', () {
      expect(PlateNumbers.candidates('IND\nKA 01 AB 1234\nSTOP'), [
        'KA01AB1234',
      ]);
      expect(PlateNumbers.candidates('MH 12\nAB 1234'), ['MH12AB1234']);
      expect(PlateNumbers.candidates('NO PARKING'), isEmpty);
    });

    test('reads a two-line Bharat-series plate', () {
      expect(PlateNumbers.candidates('22 BH\n1234 AB'), ['22BH1234AB']);
    });

    test('spaces a number as it is printed', () {
      expect(PlateNumbers.display('KA01AB1234'), 'KA 01 AB 1234');
      expect(PlateNumbers.display('22BH1234AB'), '22 BH 1234 AB');
      expect(PlateNumbers.display('TN091234'), 'TN 09 1234');
    });
  });

  group('PlateStabilizer', () {
    test('accepts a plate only after three equal reads in a row', () {
      final stabilizer = PlateStabilizer();
      expect(stabilizer.add(['KA01AB1234']), isNull);
      expect(stabilizer.add(['KA01AB1234']), isNull);
      expect(stabilizer.add(['KA01AB1234']), 'KA01AB1234');
    });

    test('a different read or an empty frame starts again', () {
      final stabilizer = PlateStabilizer();
      stabilizer
        ..add(['KA01AB1234'])
        ..add(['KA01AB1284']);
      expect(stabilizer.add(['KA01AB1234']), isNull);
      stabilizer.add(const []);
      expect(stabilizer.add(['KA01AB1234']), isNull);
      expect(stabilizer.add(['KA01AB1234']), isNull);
      expect(stabilizer.add(['KA01AB1234']), 'KA01AB1234');
    });
  });
}
