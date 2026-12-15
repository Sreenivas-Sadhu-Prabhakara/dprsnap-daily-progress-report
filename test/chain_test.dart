import 'dart:convert';

import 'package:dprsnap/domain/dates.dart';
import 'package:dprsnap/domain/dpr.dart';
import 'package:dprsnap/domain/register.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

/// The chain is the one claim in this tool that would be worthless if it were
/// only asserted, so every one of these tests mutates a **serialised** entry
/// and re-reads it, the way a person with access to the device's storage
/// would, rather than poking at an object in memory.
Register reload(Register register) =>
    Register.fromJson(jsonDecode(jsonEncode(register.toJson())) as Object?);

void main() {
  test('an empty register is neither intact nor broken', () {
    final result = verifyRegisterChain(Register.empty);
    expect(result.status, ChainStatus.empty);
    expect(result.isIntact, isFalse, reason: 'there is nothing to be intact');
    expect(result.needsAttention, isFalse);
    expect(result.headHash, chainGenesis);
    expect(result.headline, 'No reports filed yet.');
  });

  test('a register written by the app verifies, and survives storage', () {
    final register = chainedRegister(5);
    final result = verifyRegisterChain(register);
    expect(result.status, ChainStatus.intact);
    expect(result.entryCount, 5);
    expect(result.brokenIndex, isNull);
    expect(result.headline, contains('Chain intact across 5 report(s)'));

    expect(
      verifyRegisterChain(reload(register)).status,
      ChainStatus.intact,
      reason: 'the hash must survive a round trip through JSON',
    );
  });

  test('the first entry points at the genesis string, not at nothing', () {
    final register = chainedRegister(1);
    expect(register.dprs.single.prevHash, chainGenesis);

    // Blanking it is itself a tamper, and must not look like a fresh chain.
    final raw =
        jsonDecode(jsonEncode(register.toJson())) as Map<String, dynamic>;
    (raw['dprs'] as List)[0]['prevHash'] = '';
    final broken = verifyRegisterChain(Register.fromJson(raw));
    expect(broken.status, ChainStatus.broken);
    expect(broken.brokenIndex, 0);
  });

  group('mutating a stored entry breaks the chain and is named', () {
    Register tamper(
      Register register,
      int index,
      void Function(Map<String, dynamic> entry) change,
    ) {
      final raw =
          jsonDecode(jsonEncode(register.toJson())) as Map<String, dynamic>;
      change((raw['dprs'] as List)[index] as Map<String, dynamic>);
      return Register.fromJson(raw);
    }

    test('changing a head count in the middle names that entry', () {
      final register = chainedRegister(5);
      final tampered = tamper(register, 2, (entry) {
        (entry['manpower'] as List)[0]['count'] = 60;
      });

      final result = verifyRegisterChain(tampered);
      expect(result.status, ChainStatus.broken);
      expect(result.brokenIndex, 2, reason: 'the third entry was changed');
      expect(result.brokenId, 'd-3');
      expect(result.brokenReportDate, const SiteDate(2026, 3, 12));
      expect(result.reason, contains('changed after it was filed'));
      expect(result.headline, contains('CHAIN BROKEN at entry 3 of 5'));
      expect(result.headline, contains('12 Mar 2026'));
    });

    test('moving the report date breaks it', () {
      final tampered = tamper(chainedRegister(3), 1, (entry) {
        entry['reportDate'] = '2026-03-14';
      });
      expect(verifyRegisterChain(tampered).brokenIndex, 1);
    });

    test('back-dating the recording time breaks it', () {
      // The attack this tool exists to stop: making a report look like it was
      // written on the day.
      final tampered = tamper(chainedRegister(3), 2, (entry) {
        entry['recordedAt'] = '2026-03-12T05:00:00.000Z';
      });
      final result = verifyRegisterChain(tampered);
      expect(result.status, ChainStatus.broken);
      expect(result.brokenIndex, 2);
    });

    test('swapping one photograph for another breaks it', () {
      final register = Register.empty.appended(
        sealedDpr(
          reportDate: const SiteDate(2026, 3, 10),
          recordedAt: DateTime(2026, 3, 10, 18),
          prevHash: chainGenesis,
          photos: <SitePhoto>[
            SitePhoto(
              id: 'p-1',
              bytesBase64: tinyJpegBase64,
              takenAt: DateTime(2026, 3, 10, 9),
            ),
          ],
        ),
      );
      expect(verifyRegisterChain(register).status, ChainStatus.intact);

      final tampered = tamper(register, 0, (entry) {
        (entry['photos'] as List)[0]['bytesBase64'] =
            '${tinyJpegBase64.substring(0, tinyJpegBase64.length - 4)}AAA=';
      });
      expect(
        verifyRegisterChain(tampered).status,
        ChainStatus.broken,
        reason: 'the chain covers the picture, not just the words',
      );
    });

    test('moving a photograph position breaks it', () {
      final register = Register.empty.appended(
        sealedDpr(
          reportDate: const SiteDate(2026, 3, 10),
          recordedAt: DateTime(2026, 3, 10, 18),
          prevHash: chainGenesis,
          photos: <SitePhoto>[
            SitePhoto(
              id: 'p-1',
              bytesBase64: tinyJpegBase64,
              takenAt: DateTime(2026, 3, 10, 9),
              geotag: Geotag(
                latMicro: 12971599,
                lonMicro: 77594566,
                accuracyMetres: 8,
                at: DateTime(2026, 3, 10, 9),
              ),
            ),
          ],
        ),
      );
      final tampered = tamper(register, 0, (entry) {
        (entry['photos'] as List)[0]['geotag']['latMicro'] = 19075984;
      });
      expect(verifyRegisterChain(tampered).status, ChainStatus.broken);
    });

    test('repairing the entry hash still breaks the link to the next one', () {
      // The realistic attack: change a report AND recompute its own hash. The
      // next report still points at the old hash, so it breaks there.
      final register = chainedRegister(4);
      final raw =
          jsonDecode(jsonEncode(register.toJson())) as Map<String, dynamic>;
      final entry = (raw['dprs'] as List)[1] as Map<String, dynamic>;
      (entry['manpower'] as List)[0]['count'] = 60;
      final repaired = Dpr.fromJson(entry)!;
      entry['entryHash'] = hashForDpr(repaired, repaired.prevHash);

      final result = verifyRegisterChain(Register.fromJson(raw));
      expect(result.status, ChainStatus.broken);
      expect(
        result.brokenIndex,
        2,
        reason: 'entry 2 was repaired, so entry 3 is where it shows',
      );
      expect(result.reason, contains('removed, inserted or moved'));
    });

    test('removing an entry from the middle breaks the link', () {
      final register = chainedRegister(5);
      final raw =
          jsonDecode(jsonEncode(register.toJson())) as Map<String, dynamic>;
      (raw['dprs'] as List).removeAt(2);
      final result = verifyRegisterChain(Register.fromJson(raw));
      expect(result.status, ChainStatus.broken);
      expect(result.brokenIndex, 2);
      expect(result.brokenId, 'd-4');
      expect(result.reason, contains('removed, inserted or moved'));
    });

    test('reordering two entries breaks the link', () {
      final register = chainedRegister(4);
      final raw =
          jsonDecode(jsonEncode(register.toJson())) as Map<String, dynamic>;
      final list = raw['dprs'] as List;
      final held = list[1];
      list[1] = list[2];
      list[2] = held;
      expect(
        verifyRegisterChain(Register.fromJson(raw)).status,
        ChainStatus.broken,
      );
    });
  });

  group('the known blind spot: deleting from the end', () {
    test('truncation leaves a chain that verifies, and that is the point of '
        'the receipt', () {
      final full = chainedRegister(5);
      final receiptHead = full.headHash;
      final receiptCount = full.dprs.length;

      final raw = jsonDecode(jsonEncode(full.toJson())) as Map<String, dynamic>;
      (raw['dprs'] as List).removeRange(3, 5);
      final truncated = Register.fromJson(raw);

      expect(
        verifyRegisterChain(truncated).status,
        ChainStatus.intact,
        reason: 'nothing inside the register says how long it should be',
      );

      // What does catch it: the head and the count, held outside the register
      // by whoever was sent a report or a receipt.
      expect(truncated.headHash, isNot(receiptHead));
      expect(truncated.dprs.length, lessThan(receiptCount));
    });
  });

  group('the canonical form is version tagged', () {
    test('this build hashes under dprsnap-dpr-v1', () {
      expect(knownCanonicalVersions, contains(dprCanonicalVersionV1));
      expect(
        chainedRegister(1).dprs.single.canonicalVersion,
        dprCanonicalVersionV1,
      );
    });

    test('an entry in an unknown form is unverifiable, never intact', () {
      // Trap this exists for: a later version adds a field and a new tag.
      // Entries under the old tag must keep verifying; an entry under a tag
      // this build does not know must say so instead of passing.
      final raw =
          jsonDecode(jsonEncode(chainedRegister(3).toJson()))
              as Map<String, dynamic>;
      (raw['dprs'] as List)[1]['canonicalVersion'] = 'dprsnap-dpr-v2';

      final result = verifyRegisterChain(Register.fromJson(raw));
      expect(result.status, ChainStatus.unverifiable);
      expect(result.isIntact, isFalse);
      expect(result.needsAttention, isTrue);
      expect(result.brokenIndex, 1);
      expect(result.headline, contains('CANNOT BE VERIFIED'));
      expect(result.headline, contains('dprsnap-dpr-v2'));
    });

    test('hashing refuses an unknown form rather than inventing a hash', () {
      final dpr = chainedRegister(1).dprs.single;
      final future = Dpr.fromJson(
        dpr.toJson()..['canonicalVersion'] = 'dprsnap-dpr-v9',
      )!;
      expect(() => hashForDpr(future, chainGenesis), throwsArgumentError);
    });

    test('the version tag is inside the hashed bytes', () {
      // So an entry cannot be re-labelled into another form and still verify.
      final dpr = chainedRegister(1).dprs.single;
      expect(dpr.entryHash, hashForDpr(dpr, chainGenesis));
      expect(dpr.entryHash, isNot(hashForDpr(dpr, 'some other prev hash')));
    });
  });

  group('the canonical form is unambiguous', () {
    test(
      'text that contains the field separators cannot forge another entry',
      () {
        // Values are length-prefixed and escaped, so a note holding a newline
        // and a colon cannot be made to look like two different fields.
        Dpr withNotes(String notes) => sealedDpr(
          reportDate: const SiteDate(2026, 3, 10),
          recordedAt: DateTime(2026, 3, 10, 18),
          prevHash: chainGenesis,
          notes: notes,
        );
        final a = withNotes('alpha\nnotes:5:bravo');
        final b = withNotes('alpha\\nnotes:5:bravo');
        expect(a.entryHash, isNot(b.entryHash));
      },
    );

    test('two reports differing only in one empty field hash differently', () {
      Dpr withReason(String reason) => sealedDpr(
        reportDate: const SiteDate(2026, 3, 10),
        recordedAt: DateTime(2026, 3, 10, 18),
        prevHash: chainGenesis,
        manpowerStatus: SectionStatus.nilOnSite,
        manpower: const <ManpowerLine>[],
        manpowerNilReason: reason,
      );
      expect(withReason('').entryHash, isNot(withReason('rain').entryHash));
    });

    test('a stated head count of zero is not the same as none stated', () {
      Dpr withHeadcount(int? headcount) => sealedDpr(
        reportDate: const SiteDate(2026, 3, 10),
        recordedAt: DateTime(2026, 3, 10, 18),
        prevHash: chainGenesis,
        headcountOnSite: headcount,
      );
      expect(withHeadcount(0).entryHash, isNot(withHeadcount(null).entryHash));
    });

    test('a hash is a sha256, so 64 hex characters', () {
      expect(
        chainedRegister(1).dprs.single.entryHash,
        matches(RegExp(r'^[0-9a-f]{64}$')),
      );
    });
  });

  test('shortHead gives something a person can compare by eye', () {
    expect(shortHead('0123456789abcdef0123'), '0123456789ab');
    expect(shortHead('short'), 'short');
  });
}
