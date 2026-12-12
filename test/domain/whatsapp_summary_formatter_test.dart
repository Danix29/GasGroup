import 'package:flutter_test/flutter_test.dart';
import 'package:gasgroup/core/utils/currency_format.dart';
import 'package:gasgroup/core/utils/pin_hasher.dart';
import 'package:gasgroup/domain/models/group_models.dart';
import 'package:gasgroup/domain/models/settlement_models.dart';
import 'package:gasgroup/domain/services/whatsapp_summary_formatter.dart';

void main() {
  group('WhatsappSummaryFormatter', () {
    Member makeFriend(String id, String name) => Member(
          id: id,
          groupId: 'g1',
          name: name,
          role: MemberRole.passenger,
          colorHex: '#2563EB',
          avatarIcon: 'person',
        );

    test('formats full Spanish summary with Pagado, Pendiente, and Ajuste statuses', () {
      final report = MonthlyBalanceReport(
        yearMonth: '2026-12',
        memberBalances: [
          MemberMonthlyBalance(
            member: makeFriend('m1', 'Ana'),
            totalOwedRaw: 12.4000,
            totalOwed: 12.40,
            isPaid: true,
            paidAmount: 12.40,
            pendingDelta: 0.0,
            tripCount: 10,
            savingsVsSolo: 20.00,
          ),
          MemberMonthlyBalance(
            member: makeFriend('m2', 'Hugo'),
            totalOwedRaw: 13.6000,
            totalOwed: 13.60,
            isPaid: true,
            paidAmount: 12.40,
            pendingDelta: 1.20,
            tripCount: 11,
            savingsVsSolo: 21.00,
          ),
          MemberMonthlyBalance(
            member: makeFriend('m3', 'Leo'),
            totalOwedRaw: 10.0000,
            totalOwed: 10.00,
            isPaid: false,
            paidAmount: 0.0,
            pendingDelta: 10.00,
            tripCount: 8,
            savingsVsSolo: 15.00,
          ),
          MemberMonthlyBalance(
            member: makeFriend('m4', 'Sofía'),
            totalOwedRaw: 11.0000,
            totalOwed: 11.00,
            isPaid: true,
            paidAmount: 12.40,
            pendingDelta: -1.40,
            tripCount: 9,
            savingsVsSolo: 16.00,
          ),
        ],
        driverSavingsVsSolo: 32.50,
        totalCarSpend: 56.16,
        totalTrips: 12,
        averageFuelPrice: 1.489,
        totalCollectibleFromFriends: 11.20,
        paidFriendsCount: 3,
        activeFriendsCount: 4,
      );

      final text = WhatsappSummaryFormatter.format(
        groupName: 'GasGroup UAH',
        report: report,
      );

      expect(text, contains('GasGroup UAH'));
      expect(text, contains('Diciembre 2026'));
      expect(text, contains('12 viajes'));
      expect(text, contains('1,489 €/L'));
      expect(text, contains('56,16 €'));
      expect(text, contains('Ana'));
      expect(text, contains('12,40 €'));
      expect(text, contains('Pagado'));
      expect(text, contains('Hugo'));
      expect(text, contains('13,60 €'));
      expect(text, contains('Pagado 12,40 € · Ajuste +1,20 €'));
      expect(text, contains('Leo'));
      expect(text, contains('10,00 €'));
      expect(text, contains('Pendiente'));
      expect(text, contains('Sofía'));
      expect(text, contains('Pagado 12,40 € · Ajuste -1,40 €'));
    });

    test('uses singular trip label when totalTrips is 1', () {
      const report = MonthlyBalanceReport(
        yearMonth: '2027-01',
        memberBalances: [],
        driverSavingsVsSolo: 0.0,
        totalCarSpend: 2.34,
        totalTrips: 1,
        averageFuelPrice: 1.500,
        totalCollectibleFromFriends: 0.0,
        paidFriendsCount: 0,
        activeFriendsCount: 0,
      );

      final text = WhatsappSummaryFormatter.format(
        groupName: 'Coche Uni',
        report: report,
      );

      expect(text, contains('Enero 2027'));
      expect(text, contains('1 viaje'));
      expect(text, isNot(contains('1 viajes')));
      expect(text, contains('1,500 €/L'));
      expect(text, contains('2,34 €'));
      expect(text, isNot(contains('Entre amigos:')));
    });

    test('formats negative net balance and Entre amigos section when otherDebts are present', () {
      final ana = makeFriend('m1', 'Ana');
      final hugo = makeFriend('m2', 'Hugo');
      final report = MonthlyBalanceReport(
        yearMonth: '2026-12',
        memberBalances: [
          MemberMonthlyBalance(
            member: ana,
            totalOwedRaw: -2.50,
            totalOwed: -2.50,
            isPaid: false,
            paidAmount: 0.0,
            pendingDelta: -2.50,
            tripCount: 3,
            savingsVsSolo: 4.00,
          ),
        ],
        driverSavingsVsSolo: 3.00,
        totalCarSpend: 12.00,
        totalTrips: 3,
        averageFuelPrice: 1.500,
        totalCollectibleFromFriends: 0.0,
        totalOwedByRegularDriver: 2.50,
        paidFriendsCount: 0,
        activeFriendsCount: 1,
        otherDebts: [
          MemberDebt(debtor: hugo, creditor: ana, amount: 1.50),
        ],
      );

      final text = WhatsappSummaryFormatter.format(
        groupName: 'GasGroup UAH',
        report: report,
        driverName: 'Carlos',
      );

      expect(text, contains('Carlos debe a Ana 2,50 €'));
      expect(text, isNot(contains('-2,50 €')));
      expect(text, contains('Entre amigos:'));
      expect(text, contains('Hugo → Ana: 1,50 €'));
    });
  });

  group('CurrencyFormat', () {
    test('formats euros, pricePerLiter, and monthYearEs in Spanish', () {
      expect(CurrencyFormat.euros(12.4), equals('12,40 €'));
      expect(CurrencyFormat.euros(0.0), equals('0,00 €'));
      expect(CurrencyFormat.euros(-0.0001), equals('0,00 €'));
      expect(CurrencyFormat.euros(1234.5), equals('1.234,50 €'));
      expect(CurrencyFormat.pricePerLiter(1.489), equals('1,489 €/L'));
      expect(CurrencyFormat.pricePerLiter(1.5), equals('1,500 €/L'));
      expect(CurrencyFormat.monthYearEs('2026-12'), equals('Diciembre 2026'));
      expect(CurrencyFormat.monthYearEs('2027-01'), equals('Enero 2027'));
      expect(
        () => CurrencyFormat.monthYearEs('2026-13'),
        throwsFormatException,
      );
    });
  });

  group('PinHasher', () {
    test('hashes and verifies PIN with salt consistently', () {
      const pin = '2468';
      const salt = 'group-uuid-1234';

      final hash = PinHasher.hashPin(pin, salt);
      final sameHash = PinHasher.hashPin(pin, salt);
      final differentSaltHash = PinHasher.hashPin(pin, 'other-group');

      expect(hash, hasLength(64));
      expect(hash, equals(sameHash));
      expect(hash, isNot(equals(pin)));
      expect(hash, isNot(equals(differentSaltHash)));

      expect(PinHasher.verifyPin(pin, salt, hash), isTrue);
      expect(PinHasher.verifyPin('9999', salt, hash), isFalse);
      expect(PinHasher.verifyPin(pin, 'other-group', hash), isFalse);
      expect(PinHasher.verifyPin(pin, salt, ''), isFalse);
    });
  });
}
