import 'package:dprsnap/domain/dates.dart';
import 'package:dprsnap/domain/dpr.dart';
import 'package:dprsnap/domain/quantity.dart';
import 'package:dprsnap/domain/register.dart';

/// A report built straight, with its hash computed properly, for tests that
/// need a register that verifies.
///
/// Tests that are about the save path use [RegisterStore] instead: this helper
/// exists for the chain, the printed report and the issue checks, which take a
/// register as a given.
Dpr sealedDpr({
  required SiteDate reportDate,
  required DateTime recordedAt,
  required String prevHash,
  String id = 'd-1',
  String preparedBy = 'R. Nair, site engineer',
  SectionStatus manpowerStatus = SectionStatus.recorded,
  List<ManpowerLine> manpower = const <ManpowerLine>[
    ManpowerLine(trade: 'mason', count: 6),
    ManpowerLine(trade: 'helper', count: 9),
  ],
  String manpowerNilReason = '',
  int? headcountOnSite,
  SectionStatus equipmentStatus = SectionStatus.recorded,
  List<EquipmentLine> equipment = const <EquipmentLine>[
    EquipmentLine(name: 'excavator', count: 1, hoursTenths: 65),
  ],
  String equipmentNilReason = '',
  SectionStatus progressStatus = SectionStatus.recorded,
  List<BlockProgress> progress = const <BlockProgress>[
    BlockProgress(
      block: 'Tower B, 4th floor',
      activity: 'slab reinforcement, bay 3',
      scopeItemId: 's-1',
    ),
  ],
  String progressNilReason = '',
  SectionStatus materialsStatus = SectionStatus.recorded,
  List<MaterialReceipt> materials = const <MaterialReceipt>[
    MaterialReceipt(
      item: 'cement OPC 53',
      quantity: Quantity(thousandths: 200000, unit: 'bag'),
      challanRef: 'DC-4471',
    ),
  ],
  String materialsNilReason = '',
  Weather? weather = const Weather(
    condition: 'Light rain',
    rainfallTenthsMm: 42,
    workStoppedTenthsHour: 15,
  ),
  List<SitePhoto> photos = const <SitePhoto>[],
  String notes = '',
  String? supersedesId,
  String supersedeReason = '',
}) {
  Dpr build(String entryHash) => Dpr(
    id: id,
    reportDate: reportDate,
    recordedAt: recordedAt,
    preparedBy: preparedBy,
    prevHash: prevHash,
    entryHash: entryHash,
    manpowerStatus: manpowerStatus,
    manpower: manpower,
    manpowerNilReason: manpowerNilReason,
    headcountOnSite: headcountOnSite,
    equipmentStatus: equipmentStatus,
    equipment: equipment,
    equipmentNilReason: equipmentNilReason,
    progressStatus: progressStatus,
    progress: progress,
    progressNilReason: progressNilReason,
    materialsStatus: materialsStatus,
    materials: materials,
    materialsNilReason: materialsNilReason,
    weather: weather,
    photos: photos,
    notes: notes,
    supersedesId: supersedesId,
    supersedeReason: supersedeReason,
  );
  return build(hashForDpr(build(''), prevHash));
}

/// A register with [count] reports chained properly, one per day, each filed
/// on the day it reports on.
Register chainedRegister(int count, {Register base = Register.empty}) {
  var register = base.copyWith(
    projectName: 'Lakeside Block B',
    scope: const <ScopeItem>[
      ScopeItem(id: 's-1', ref: 'BOQ 4.2', title: 'RCC slab works'),
    ],
  );
  for (var i = 0; i < count; i++) {
    final date = SiteDate(2026, 3, 10 + i);
    register = register.appended(
      sealedDpr(
        id: 'd-${i + 1}',
        reportDate: date,
        recordedAt: DateTime(2026, 3, 10 + i, 18, 30),
        prevHash: register.headHash,
      ),
    );
  }
  return register;
}

/// A one-pixel JPEG, so a test can put a real image in a report without
/// carrying a photograph around.
const String tinyJpegBase64 =
    '/9j/4AAQSkZJRgABAQEAYABgAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRof'
    'Hh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/wAALCAABAAEBAREA/8QAFAAB'
    'AAAAAAAAAAAAAAAAAAAACf/EABQQAQAAAAAAAAAAAAAAAAAAAAD/2gAIAQEAAD8AKp//2Q==';
