class TimetablePeriod {
  final int weekday;
  final int periodNumber;
  final int startMinute;
  final int endMinute;
  final String subjectId;
  final String subjectName;
  final String subjectCode;
  final String teacherUid;
  final String teacherName;

  const TimetablePeriod({
    required this.weekday,
    required this.periodNumber,
    required this.startMinute,
    required this.endMinute,
    required this.subjectId,
    required this.subjectName,
    required this.subjectCode,
    required this.teacherUid,
    required this.teacherName,
  });

  bool get isValid =>
      weekday >= 1 &&
      weekday <= 6 &&
      periodNumber >= 1 &&
      periodNumber <= 10 &&
      startMinute >= 0 &&
      endMinute <= 1440 &&
      startMinute < endMinute &&
      subjectId.trim().isNotEmpty &&
      subjectName.trim().isNotEmpty &&
      teacherUid.trim().isNotEmpty;

  bool containsTime(DateTime time) {
    final minute = time.hour * 60 + time.minute;

    return time.weekday == weekday &&
        minute >= startMinute &&
        minute < endMinute;
  }

  factory TimetablePeriod.fromMap(Map<String, dynamic> data) {
    final period = TimetablePeriod(
      weekday: data['weekday'] as int,
      periodNumber: data['periodNumber'] as int,
      startMinute: data['startMinute'] as int,
      endMinute: data['endMinute'] as int,
      subjectId: data['subjectId'] as String,
      subjectName: data['subjectName'] as String,
      subjectCode: data['subjectCode'] as String,
      teacherUid: data['teacherUid'] as String,
      teacherName: data['teacherName'] as String,
    );

    if (!period.isValid) {
      throw const FormatException('Invalid timetable period.');
    }

    return period;
  }

  Map<String, dynamic> toMap() => {
    'weekday': weekday,
    'periodNumber': periodNumber,
    'startMinute': startMinute,
    'endMinute': endMinute,
    'subjectId': subjectId,
    'subjectName': subjectName,
    'subjectCode': subjectCode,
    'teacherUid': teacherUid,
    'teacherName': teacherName,
  };
}

class ClassTimetable {
  final String className;
  final int revision;
  final List<TimetablePeriod> periods;

  ClassTimetable({
    required this.className,
    required this.revision,
    required List<TimetablePeriod> periods,
  }) : periods = List.unmodifiable(periods) {
    validate();
  }

  void validate() {
    if (className.trim().isEmpty || revision < 1 || periods.isEmpty) {
      throw const FormatException('Invalid class timetable.');
    }

    final keys = <String>{};

    for (final period in periods) {
      if (!period.isValid) {
        throw const FormatException('Invalid period details.');
      }

      final key = '${period.weekday}_${period.periodNumber}';

      if (!keys.add(key)) {
        throw const FormatException('Duplicate period number.');
      }
    }

    for (var day = 1; day <= 6; day++) {
      final daily = periodsForDay(day);

      for (var i = 1; i < daily.length; i++) {
        final previous = daily[i - 1];
        final current = daily[i];

        if (current.startMinute < previous.endMinute) {
          throw const FormatException('Overlapping periods.');
        }

        if (current.periodNumber <= previous.periodNumber) {
          throw const FormatException('Incorrect period order.');
        }
      }
    }
  }

  List<TimetablePeriod> periodsForDay(int weekday) {
    return periods.where((period) => period.weekday == weekday).toList()
      ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
  }

  TimetablePeriod? currentPeriod(DateTime time) {
    for (final period in periods) {
      if (period.containsTime(time)) {
        return period;
      }
    }

    return null;
  }

  factory ClassTimetable.fromMap(Map<String, dynamic> data) {
    final rawPeriods = data['periods'] as List;

    return ClassTimetable(
      className: data['className'] as String,
      revision: data['revision'] as int,
      periods: rawPeriods
          .map(
            (item) =>
                TimetablePeriod.fromMap(Map<String, dynamic>.from(item as Map)),
          )
          .toList(),
    );
  }

  Map<String, dynamic> toMap() => {
    'className': className,
    'revision': revision,
    'periods': periods.map((period) => period.toMap()).toList(),
  };
}
