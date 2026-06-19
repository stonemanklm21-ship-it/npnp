import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:intl/intl.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'dart:async';

void main() {
    WidgetsFlutterBinding.ensureInitialized();
    MobileAds.instance.initialize();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'No Pee, No Poo 🐶',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.amber),
        useMaterial3: true,
      ),
      home: const DogTrackerHome(),
    );
  }
}

class DayRecord {
  final String dog;
  final DateTime date;
  int weeCount;
  int pooCount;
  String note;

  DayRecord({
    required this.dog,
    required this.date,
    this.weeCount = 0,
    this.pooCount = 0,
    this.note = '',
  });

  String get dateKey => '${date.year}-${date.month}-${date.day}';

  String get recordKey => '$dog|$dateKey';

  Map<String, dynamic> toJson() => {
    'dog': dog,
    'date': date.toIso8601String(),
    'wee': weeCount,
    'poo': pooCount,
    'note': note,
  };

  factory DayRecord.fromJson(Map<String, dynamic> json) {
    int parseCount(dynamic value) {
      if (value is int) return value;
      if (value is bool) return value ? 1 : 0;
      if (value is String) {
        if (value == 'true') return 1;
        if (value == 'false') return 0;
        return int.tryParse(value) ?? 0;
      }
      return 0;
    }

    return DayRecord(
      dog: json['dog'] as String,
      date: DateTime.parse(json['date'] as String),
      weeCount: parseCount(json['wee']),
      pooCount: parseCount(json['poo']),
      note: json['note'] as String? ?? '',
    );
  }

  factory DayRecord.fromString(String value) {
    final parts = value.split('|');

    int parseCount(String text) {
      if (text == 'true') return 1;
      if (text == 'false') return 0;
      return int.tryParse(text) ?? 0;
    }

    if (parts.length == 5) {
      return DayRecord(
        dog: parts[1],
        date: DateTime.parse(parts[2]),
        weeCount: parseCount(parts[3]),
        pooCount: parseCount(parts[4]),
                note: parts.length > 4
        ? parts.sublist(4).join('|')
        : ''
      );
    }

    if (parts.length == 4) {
      return DayRecord(
        dog: parts[0],
        date: DateTime.parse(parts[1]),
        weeCount: parseCount(parts[2]),
        pooCount: parseCount(parts[3]),
        note: parts.length > 4
        ? parts.sublist(4).join('|')
        : ''
      );
    }

    if (parts.length == 3) {
      return DayRecord(
        dog: 'Dog 1',
        date: DateTime.parse(parts[0]),
        weeCount: parseCount(parts[1]),
        pooCount: parseCount(parts[2]),
      );
    }

    throw FormatException('Invalid record format', value);
  }

  String toStorageString() {
    return '$dog|${date.toIso8601String()}|$weeCount|$pooCount|$note';
  }
}

class DogTrackerHome extends StatefulWidget {
  const DogTrackerHome({super.key});

  @override
  State<DogTrackerHome> createState() => _DogTrackerHomeState();
}

class _DogTrackerHomeState extends State<DogTrackerHome> {
BannerAd? _bannerAd;
  bool _isAdLoaded = false;

  late DateTime _focusedDay;
  late DateTime _selectedDay;
  late DateTime _installDate;
  late List<String> _dogs;
  int _selectedDogIndex = 0;
  final Map<String, DayRecord> _records = {};
  late SharedPreferences _prefs;
  bool _isLoading = true;
  bool _setupComplete = false;
  final TextEditingController _setupDogNameController = TextEditingController();
  final List<String> _initialDogNames = [];

  String get _selectedDog => _dogs[_selectedDogIndex];

@override
  void initState() {
  super.initState();

  final now = DateTime.now();
  _focusedDay = now;
  _selectedDay = now;

  _loadData();

  _bannerAd = BannerAd(
    adUnitId: "ca-app-pub-3940256099942544/6300978111", // Test ad unit ID
    size: AdSize.banner,
    request: const AdRequest(),
    listener: BannerAdListener(
      onAdLoaded: (ad) {
        setState(() {
          _isAdLoaded = true;
        });
      },
      onAdFailedToLoad: (ad, error) {
        ad.dispose();
      },
    ),
  );

  _bannerAd!.load();
}

  @override
  void dispose() {
    _setupDogNameController.dispose();
      _bannerAd?.dispose(); 
    super.dispose();
  }

  Future<void> _loadData() async {
      _dogs = [];
    _prefs = await SharedPreferences.getInstance();
    final dogs = _prefs.getStringList('dogs') ?? [];
    final recordsJson = _prefs.getStringList('day_records') ?? [];
    final setupComplete = _prefs.getBool('setup_complete') ?? false;
    final installDateString = _prefs.getString('install_date');
    DateTime? storedInstallDate = installDateString != null
        ? DateTime.tryParse(installDateString)
        : null;

    DateTime? earliestRecordDate;
    final tempRecords = <String, DayRecord>{};

    for (final recordString in recordsJson) {
      try {
        final record = DayRecord.fromString(recordString);
        tempRecords[record.recordKey] = record;
        if (!_dogs.contains(record.dog)) {
          _dogs.add(record.dog);
        }
        if (earliestRecordDate == null || record.date.isBefore(earliestRecordDate)) {
          earliestRecordDate = record.date;
        }
      } catch (_) {
        // Skip malformed record
      }
    }

    if (storedInstallDate != null) {
      _installDate = DateTime(
        storedInstallDate.year,
        storedInstallDate.month,
        storedInstallDate.day,
      );
    } else {
      _installDate = earliestRecordDate ?? DateTime.now();
      await _prefs.setString('install_date', _installDate.toIso8601String());
    }

    setState(() {
      _records.clear();
      _records.addAll(tempRecords);
      _dogs = dogs;
      _setupComplete = setupComplete;

      if (_dogs.isNotEmpty) {
        _setupComplete = true;
      }

      if (_dogs.isEmpty && _setupComplete) {
        _dogs = ['Dog 1'];
      }

      _selectedDogIndex = _prefs.getInt('selected_dog_index') ?? 0;
      if (_selectedDogIndex >= _dogs.length) {
        _selectedDogIndex = 0;
      }

      _isLoading = false;
    });
  }

  Future<void> _saveData() async {
    final recordStrings = _records.values
        .map((record) => record.toStorageString())
        .toList();
    await _prefs.setStringList('day_records', recordStrings);
    await _prefs.setStringList('dogs', _dogs);
    await _prefs.setInt('selected_dog_index', _selectedDogIndex);
    await _prefs.setBool('setup_complete', _setupComplete);
    await _prefs.setString('install_date', _installDate.toIso8601String());
  }

  void _onMenuSelected(String value) {
    if (value == 'calendar') {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              CalendarPage(dog: _selectedDog, records: _selectedDogRecords),
        ),
      );
    } else if (value == 'stats') {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => StatsPage(
            dog: _selectedDog,
            monthDaysCount: _getMonthDaysCount(),
            allTimeDaysCount: _getAllTimeDaysCount(),
            totalIncidentCount: _getTotalIncidentCount(),
            cleanStreak: _getCleanStreak(),
          ),
        ),
      );
    } else if (value == 'manage') {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ManageDogsPage(
            dogs: _dogs,
            onAddDog: (dogName) {
              if (_dogs.contains(dogName)) return;
              setState(() {
                _dogs.add(dogName);
                _selectedDogIndex = _dogs.length - 1;
              });
              _saveData();
            },
            onRemoveDog: (dogName) {
              if (_dogs.length <= 1) return;
              setState(() {
                final index = _dogs.indexOf(dogName);
                if (index != -1) {
                  _records.removeWhere((key, record) => record.dog == dogName);
                  _dogs.removeAt(index);
                  if (_selectedDogIndex >= _dogs.length) {
                    _selectedDogIndex = _dogs.length - 1;
                  }
                }
              });
              _saveData();
            },
          ),
        ),
      );
    } else if (value == 'about') {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const AboutPage()),
      );
    }else if (value == 'privacy') {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const PrivacyPolicyPage()),
      );
    } else if (value == 'support') {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => const SupportPage(),
    ),
  );
  }
  }

  Widget _buildInitialSetup() { // Build the initial setup UI, first time use only
    void addDogName() {
      final dogName = _setupDogNameController.text.trim();
      if (dogName.isEmpty) {
        return;
      }
      if (_initialDogNames.contains(dogName) || _dogs.contains(dogName)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('That dog is already listed.')),
        );
        return;
      }
      setState(() {
        _initialDogNames.add(dogName);
        _setupDogNameController.clear();
      });
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text(
            'Welcome to No Pee, No Poo 🐶',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          const Text(
            'Set up your pups so you can track accidents and celebrate clean days.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _setupDogNameController,
                  decoration: const InputDecoration(
                    labelText: 'Dog name',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => addDogName(),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(onPressed: addDogName, child: const Text('Add')),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            children: _initialDogNames
                .map(
                  (dog) => Chip(
                    label: Text(dog),
                    onDeleted: () {
                      setState(() {
                        _initialDogNames.remove(dog);
                      });
                    },
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 32),
          ElevatedButton(
            onPressed: _initialDogNames.isEmpty
                ? null
                : () {
                    setState(() {
                      _dogs = List.of(_initialDogNames);
                      _selectedDogIndex = 0;
                      _setupComplete = true;
                    });
                    _saveData();
                  },
            child: const Text('Start tracking'),
          ),
        ],
      ),
    );
  }

  String _recordKeyForDate(DateTime day, {String? dog}) {
    final normalizedDay = DateTime(day.year, day.month, day.day);
    final currentDog = dog ?? _selectedDog;
    return '$currentDog|${normalizedDay.year}-${normalizedDay.month}-${normalizedDay.day}';
  }

  DayRecord? _getRecord(DateTime day) {
    final key = _recordKeyForDate(day);
    return _records[key];
  }

  DayRecord _getOrCreateRecord(DateTime day) {
    final key = _recordKeyForDate(day);
    if (!_records.containsKey(key)) {
      _records[key] = DayRecord(
        dog: _selectedDog,
        date: DateTime(day.year, day.month, day.day),
      );
    }
    return _records[key]!;
  }

  List<DayRecord> get _selectedDogRecords {
    return _records.values
        .where(
          (record) =>
              record.dog == _selectedDog &&
              (record.weeCount > 0 || record.pooCount > 0),
        )
        .toList();
  }

  bool _isFutureDay(DateTime day) {
    final today = DateTime.now();
    final normalizedToday = DateTime(today.year, today.month, today.day);
    final normalizedDay = DateTime(day.year, day.month, day.day);
    return normalizedDay.isAfter(normalizedToday);
  }

  int _getMonthDaysCount() {
    final now = DateTime.now();
    final firstDay = DateTime(now.year, now.month, 1);
    final lastDay = DateTime(now.year, now.month + 1, 0);

    return _selectedDogRecords.where((record) {
      return record.date.isAfter(firstDay.subtract(const Duration(days: 1))) &&
          record.date.isBefore(lastDay.add(const Duration(days: 1)));
    }).length;
  }

  int _getAllTimeDaysCount() {
    return _selectedDogRecords.length;
  }

  int _getTotalIncidentCount() {
    return _selectedDogRecords.fold<int>(0, (sum, record) {
      return sum + record.weeCount + record.pooCount;
    });
  }

  int _getCleanStreak() {
    final today = DateTime.now();
    final normalizedToday = DateTime(today.year, today.month, today.day);
    final normalizedInstallDate = DateTime(
      _installDate.year,
      _installDate.month,
      _installDate.day,
    );

    int streak = 0;
    DateTime currentDay = normalizedToday;

    while (!currentDay.isBefore(normalizedInstallDate)) {
      final record = _getRecord(currentDay);
      if (record != null && (record.weeCount > 0 || record.pooCount > 0)) {
        break;
      }
      streak++;
      currentDay = currentDay.subtract(const Duration(days: 1));
    }

    return streak;
  }

  int _getCurrentStreak() {
    final sortedDays = _selectedDogRecords.map((record) => record.date).toList()
      ..sort();

    if (sortedDays.isEmpty) return 0;

    int streak = 1;
    for (int i = sortedDays.length - 1; i > 0; i--) {
      final diff = sortedDays[i].difference(sortedDays[i - 1]).inDays;
      if (diff == 1) {
        streak++;
      } else {
        break;
      }
    }

    return streak;
  }

  Future<void> _addDog() async {
    final nameController = TextEditingController();
    String? error;

    await showDialog<void>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Add Dog'),
              content: TextField(
                controller: nameController,
                decoration: InputDecoration(
                  labelText: 'Dog name',
                  errorText: error,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () {
                    final name = nameController.text.trim();
                    if (name.isEmpty) {
                      setDialogState(() {
                        error = 'Enter a dog name';
                      });
                      return;
                    }
                    if (name.contains('|')) {
                      setDialogState(() {
                        error = 'Names cannot contain |';
                      });
                      return;
                    }
                    if (_dogs.contains(name)) {
                      setDialogState(() {
                        error = 'Dog already exists';
                      });
                      return;
                    }

                    setState(() {
                      _dogs.add(name);
                      _selectedDogIndex = _dogs.length - 1;
                    });
                    _saveData();
                    Navigator.pop(context);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _deleteDog() async {
    if (_dogs.length <= 1) {
      return;
    }

    final dogName = _selectedDog;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Delete Dog'),
          content: Text('Delete "$dogName" and all its records?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    setState(() {
      _records.removeWhere((key, record) => record.dog == dogName);
      _dogs.removeAt(_selectedDogIndex);
      if (_selectedDogIndex >= _dogs.length) {
        _selectedDogIndex = _dogs.length - 1;
      }
    });
    _saveData();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('No Pee, No Poo 🐶')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

if (!_setupComplete) {
  return Scaffold(
    appBar: AppBar(title: const Text('No Pee, No Poo 🐶')),

    body: Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.purple.shade50,
                      Colors.blue.shade100,
                      Colors.orange.shade50,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
              ),
              Positioned(
                top: 20,
                left: 20,
                child: Opacity(
                  opacity: 0.25,
                  child: Text('🐾', style: TextStyle(fontSize: 120)),
                ),
              ),
              Positioned(
                bottom: 40,
                right: 10,
                child: Opacity(
                  opacity: 0.25,
                  child: Text('🐶', style: TextStyle(fontSize: 140)),
                ),
              ),
              Positioned.fill(
                child: _buildInitialSetup(),
              ),
            ],
          ),
        ),

        if (_isAdLoaded)
          SizedBox(
            height: _bannerAd!.size.height.toDouble(),
            child: AdWidget(ad: _bannerAd!),
          ),
      ],
    ),
  );
}
    return Scaffold( //Main screen architecture
      appBar: AppBar(
        title: const Text('No Pee, No Poo 🐶'),
        centerTitle: true,
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.menu),
            onSelected: _onMenuSelected,
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'stats', child: Text('Stats')),
              const PopupMenuItem(value: 'manage', child: Text('Manage Pups')),
              const PopupMenuItem(value: 'about', child: Text('About')),
            const PopupMenuItem(value: 'privacy', child: Text('Privacy Policy')),
            const PopupMenuItem(value: 'support', child: Text('Support Dev\'s Pups')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.purple.shade50,
                  Colors.blue.shade100,
                  Colors.orange.shade50,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          Positioned(
            top: 20,
            left: 20,
            child: Opacity(
              opacity: 0.25,
              child: Text('🐾', style: TextStyle(fontSize: 120)),
            ),
          ), // Paw emoji
          Positioned(
            bottom: 40,
            right: 10,
            child: Opacity(
              opacity: 0.25,
              child: Text('🐶', style: TextStyle(fontSize: 140)),
            ),
          ), // Dog emoji
          Positioned.fill(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  color: Colors.white.withValues(alpha: 0.92),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  elevation: 4,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Good doggo vibes!',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Colors.deepPurple,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Tracking how much of a good pup ${_selectedDog.isNotEmpty ? _selectedDog : 'your pup'} is!',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  color: Colors.white.withValues(alpha: 0.92),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  elevation: 4,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Choose which pup to track:',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<int>(
                          initialValue: _selectedDogIndex,
                          decoration: const InputDecoration(
                            labelText: 'Dog',
                            border: OutlineInputBorder(),
                          ),
                          items: List.generate(
                            _dogs.length,
                            (index) => DropdownMenuItem(
                              value: index,
                              child: Text(_dogs[index]),
                            ),
                          ),
                          onChanged: (index) {
                            if (index == null) return;
                            setState(() {
                              _selectedDogIndex = index;
                            });
                            _saveData();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Card(
  child: Padding(
    padding: const EdgeInsets.all(8),
    child: LayoutBuilder(
      builder: (context, constraints) {
        return ClipRect(
          child:TableCalendar(
          firstDay: DateTime.utc(2024, 1, 1),
          lastDay: DateTime.utc(2030, 12, 31),
          focusedDay: _focusedDay,
          sixWeekMonthsEnforced: false,

                      selectedDayPredicate: (day) => _selectedDay == day,
                      onDaySelected: (selectedDay, focusedDay) {
                        if (_isFutureDay(selectedDay)) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Cannot log incidents for future days.'),
                            ),
                          );
                          return;
                        }
                        setState(() {
                          _selectedDay = selectedDay;
                          _focusedDay = focusedDay;
                        });
                        _showDayDetails(selectedDay);
                      },
                      onPageChanged: (focusedDay) {
                        _focusedDay = focusedDay;
                      },
                      headerStyle: const HeaderStyle(formatButtonVisible: false),
                      availableCalendarFormats: const {CalendarFormat.month: 'Month'},
                      calendarBuilders: CalendarBuilders(
                        defaultBuilder: (context, day, focusedDay) {
                          final record = _getRecord(day);
                          final weeCount = record?.weeCount ?? 0;
                          final pooCount = record?.pooCount ?? 0;
                          final incidentCount = weeCount + pooCount;
                          final hasIncident = incidentCount > 0;
                          final today = DateTime.now();
                          final normalizedToday = DateTime(
                            today.year,
                            today.month,
                            today.day,
                          );
                          final normalizedInstallDate = DateTime(
                            _installDate.year,
                            _installDate.month,
                            _installDate.day,
                          );
                          final normalizedDay = DateTime(day.year, day.month, day.day);
                          final isFutureDay = normalizedDay.isAfter(normalizedToday);
                          final isBeforeInstall = normalizedDay.isBefore(normalizedInstallDate);
                          final showStar = !hasIncident && !isFutureDay && !isBeforeInstall;
                          final bgColor = hasIncident
                              ? Colors.red.withValues(
                                  alpha: (0.25 + 0.12 * (incidentCount - 1)).clamp(0.25, 0.75),
                                )
                              : Colors.transparent;

                          return AspectRatio(
                            aspectRatio: 1,
                            child: Container(
                              margin: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: bgColor,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              alignment: Alignment.center,    
child: FittedBox(
  fit: BoxFit.scaleDown,
child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '${day.day}',
                                    style: TextStyle(
                                      color: Colors.black,
                                      fontWeight: hasIncident
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                      fontSize: 13,
                                    ),
                                  ),
                                  if (hasIncident) ...[
                                    const SizedBox(height: 2),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        if (weeCount > 0)
                                          Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Text(
                                                '💧',
                                                style: TextStyle(fontSize: 14),
                                              ),
                                              Text(
                                                '$weeCount',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.black,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                        if (weeCount > 0 && pooCount > 0)
                                          const SizedBox(width: 6),
                                        if (pooCount > 0)
                                          Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Text(
                                                '💩',
                                                style: TextStyle(fontSize: 14),
                                              ),
                                              Text(
                                                '$pooCount',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.black,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                      ],
                                    ),
                                  ] else if (showStar) ...[
                                    const SizedBox(height: 2),
                                    const Text(
                                      '⭐',
                                      style: TextStyle(fontSize: 16, color: Colors.black),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            ),
                          );
                        },
                        todayBuilder: (context, day, focusedDay) {
                          final record = _getRecord(day);
                          final weeCount = record?.weeCount ?? 0;
                          final pooCount = record?.pooCount ?? 0;
                          final incidentCount = weeCount + pooCount;
                          final hasIncident = incidentCount > 0;
                          final normalizedInstallDate = DateTime(
                            _installDate.year,
                            _installDate.month,
                            _installDate.day,
                          );
                          final normalizedDay = DateTime(day.year, day.month, day.day);
                          final today = DateTime.now();
                          final normalizedToday = DateTime(
                            today.year,
                            today.month,
                            today.day,
                          );
                          final isFutureDay = normalizedDay.isAfter(normalizedToday);
                          final isBeforeInstall = normalizedDay.isBefore(normalizedInstallDate);
                          final showStar = !hasIncident && !isFutureDay && !isBeforeInstall;
                          final bgColor = Colors.black.withValues(alpha: 0.08);

                          return AspectRatio(
                            aspectRatio: 1,
                            child: Container(
                              margin: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: bgColor,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.black, width: 2),
                              ),
                              alignment: Alignment.center,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '${day.day}',
                                    style: TextStyle(
                                      color: Colors.black,
                                      fontWeight: hasIncident
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                      fontSize: 13,
                                    ),
                                  ),
                                  if (hasIncident) ...[
                                    const SizedBox(height: 2),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        if (weeCount > 0)
                                          Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Text(
                                                '💧',
                                                style: TextStyle(fontSize: 14),
                                              ),
                                              Text(
                                                '$weeCount',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.black,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                        if (weeCount > 0 && pooCount > 0)
                                          const SizedBox(width: 6),
                                        if (pooCount > 0)
                                          Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Text(
                                                '💩',
                                                style: TextStyle(fontSize: 14),
                                              ),
                                              Text(
                                                '$pooCount',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.black,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                      ],
                                    ),
                                  ] else if (showStar) ...[
                                    const SizedBox(height: 2),
                                    const Text(
                                      '⭐',
                                      style: TextStyle(fontSize: 16, color: Colors.black),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                        selectedBuilder: (context, day, focusedDay) {
                          final record = _getRecord(day);
                          final weeCount = record?.weeCount ?? 0;
                          final pooCount = record?.pooCount ?? 0;
                          final incidentCount = weeCount + pooCount;
                          final hasIncident = incidentCount > 0;
                          final today = DateTime.now();
                          final normalizedToday = DateTime(
                            today.year,
                            today.month,
                            today.day,
                          );
                          final normalizedInstallDate = DateTime(
                            _installDate.year,
                            _installDate.month,
                            _installDate.day,
                          );
                          final normalizedDay = DateTime(day.year, day.month, day.day);
                          final isFutureDay = normalizedDay.isAfter(normalizedToday);
                          final isBeforeInstall = normalizedDay.isBefore(normalizedInstallDate);
                          final showStar = !hasIncident && !isFutureDay && !isBeforeInstall;
                          final bgColor = Colors.black.withValues(alpha: 0.08);

                          return AspectRatio(
                            aspectRatio: 1,
                            child: Container(
                              margin: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: bgColor,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.black, width: 2),
                              ),
                              alignment: Alignment.center,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '${day.day}',
                                    style: TextStyle(
                                      color: Colors.black,
                                      fontWeight: hasIncident
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                      fontSize: 13,
                                    ),
                                  ),
                                  if (hasIncident) ...[
                                    const SizedBox(height: 2),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        if (weeCount > 0)
                                          Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Text(
                                                '💧',
                                                style: TextStyle(fontSize: 14),
                                              ),
                                              Text(
                                                '$weeCount',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.black,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                        if (weeCount > 0 && pooCount > 0)
                                          const SizedBox(width: 6),
                                        if (pooCount > 0)
                                          Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Text(
                                                '💩',
                                                style: TextStyle(fontSize: 14),
                                              ),
                                              Text(
                                                '$pooCount',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.black,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                      ],
                                    ),
                                  ] else if (showStar) ...[
                                    const SizedBox(height: 2),
                                    const Text(
                                      '⭐',
                                      style: TextStyle(fontSize: 16, color: Colors.black),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    )
        );
      },
                  ),
  ),
),
                const SizedBox(height: 20),
                Card(
                  color: Colors.green.withValues(alpha: 0.15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: Colors.green,
                          child: const Text('🐾'),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Clean Day Streak',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${_getCleanStreak()} days',
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
          ),
        ),

        if (_isAdLoaded)
          SizedBox(
            height: _bannerAd!.size.height.toDouble(),
            child: AdWidget(ad: _bannerAd!),
          ),
      ],
    ),
  );
}
  void _showDayDetails(DateTime day) {
    final record = _getOrCreateRecord(day);

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return DayDetailsDialog(
          date: day,
          record: record,
          onSave: () {
            setState(() {});
            _saveData();
            Navigator.pop(context);
          },
        );
      },
    );
  }

  Widget _buildStatBox(String label, String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: Colors.grey),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class DayDetailsDialog extends StatefulWidget {
  final DateTime date;
  final DayRecord record;
  final VoidCallback onSave;

  const DayDetailsDialog({
    super.key,
    required this.date,
    required this.record,
    required this.onSave,
  });

  @override
  State<DayDetailsDialog> createState() => _DayDetailsDialogState();
}

class _DayDetailsDialogState extends State<DayDetailsDialog> {
  late int _weeCount;
  late int _pooCount;
  final TextEditingController _noteController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _weeCount = widget.record.weeCount;
    _pooCount = widget.record.pooCount;
    _noteController.text = widget.record.note;
  }

  void _changeCount(bool isWee, int delta) {
    setState(() {
      if (isWee) {
        _weeCount = (_weeCount + delta).clamp(0, 99);
      } else {
        _pooCount = (_pooCount + delta).clamp(0, 99);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final formattedDate = DateFormat('MMMM dd, yyyy').format(widget.date);

    return AlertDialog(
      title: Text(formattedDate),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildCounterRow(
            'Pee',
            _weeCount,
            () => _changeCount(true, -1),
            () => _changeCount(true, 1),
          ),
          const SizedBox(height: 8),
          _buildCounterRow(
            'Poo',
            _pooCount,
            () => _changeCount(false, -1),
            () => _changeCount(false, 1),
          ),
          
const SizedBox(height: 12),

TextField(
  controller: _noteController,
  decoration: const InputDecoration(
    labelText: 'Notes',
    border: OutlineInputBorder(),
  ),
  maxLines: 2,
),

        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () {
            widget.record.weeCount = _weeCount;
            widget.record.pooCount = _pooCount;
            widget.record.note = _noteController.text;
            widget.onSave();
          },
          child: const Text('Save'),
        ),
      ],
    );
  }

  Widget _buildCounterRow(
    String label,
    int value,
    VoidCallback onDecrement,
    VoidCallback onIncrement,
  ) {
    return Row(
      children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: 16))),
        IconButton(
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: onDecrement,
        ),
        Text(
          '$value',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        IconButton(
          icon: const Icon(Icons.add_circle_outline),
          onPressed: onIncrement,
        ),
      ],
    );
  }
}

class CalendarPage extends StatelessWidget {
  final String dog;
  final List<DayRecord> records;

  const CalendarPage({super.key, required this.dog, required this.records});

  @override
  Widget build(BuildContext context) {
    final sortedRecords = records..sort((a, b) => b.date.compareTo(a.date));

    return Scaffold(
      appBar: AppBar(title: Text('Calendar for $dog')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Calendar view for $dog',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            const Text(
              'Tap a day to log or view incidents. Swipe through months to track your pup.',
              style: TextStyle(fontSize: 16),
            ),
          ],
        ),
      ),
    );
  }
}

class StatsPage extends StatefulWidget {
  final String dog;
  final int monthDaysCount;
  final int allTimeDaysCount;
  final int totalIncidentCount;
  final int cleanStreak;

  const StatsPage({
    super.key,
    required this.dog,
    required this.monthDaysCount,
    required this.allTimeDaysCount,
    required this.totalIncidentCount,
    required this.cleanStreak,
  });

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {

  BannerAd? _bannerAd;
  bool _isAdLoaded = false;

  @override
  void initState() {
    super.initState();

    _bannerAd = BannerAd(
      adUnitId: "ca-app-pub-3940256099942544/6300978111", // test ad
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          setState(() {
            _isAdLoaded = true;
          });
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
        },
      ),
    );

    _bannerAd!.load();
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Stats')),

      body: Column(
        children: [

          Expanded(
            child: Stack(
              children: [
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.orange.shade50,
                        Colors.blue.shade100,
                        Colors.purple.shade50
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                ),

                Positioned(
                  top: 20,
                  right: 10,
                  child: Opacity(
                    opacity: 0.25,
                    child: Text('🐾', style: TextStyle(fontSize: 120)),
                  ),
                ),

                Positioned(
                  bottom: 40,
                  left: 10,
                  child: Opacity(
                    opacity: 0.25,
                    child: Text('🐶', style: TextStyle(fontSize: 140)),
                  ),
                ),

                Positioned.fill(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const SizedBox(height: 16),

                      const Text(
                        'Paw-some Stats',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: Colors.deepOrange,
                        ),
                      ),

                      const SizedBox(height: 8),

                      Text(
                        'Clean streaks and incident totals for ${widget.dog}.',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),

                      const SizedBox(height: 24),

                      _buildStatCard(
                        'Clean streak',
                        '${widget.cleanStreak} days',
                        const Color.fromARGB(255, 31, 175, 36),
                      ),

                      const SizedBox(height: 12),

                      _buildStatCard(
                        'Incident days this month',
                        '${widget.monthDaysCount}',
                        Colors.blue,
                      ),

                      const SizedBox(height: 12),

                      _buildStatCard(
                        'Incident days all time',
                        '${widget.allTimeDaysCount}',
                        Colors.orange,
                      ),

                      const SizedBox(height: 12),

                      _buildStatCard(
                        'Total incidents',
                        '${widget.totalIncidentCount}',
                        Colors.red,
                      ),

                      const SizedBox(height: 24),

                      const Text(
                        'Keep going! Every clean day is a tail wag.',
                        style:
                            TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ✅ Banner ad
          if (_isAdLoaded)
            SizedBox(
              height: _bannerAd!.size.height.toDouble(),
              child: AdWidget(ad: _bannerAd!),
            ),
        ],
      ),
    );
  }

  Widget _buildStatCard(String label, String value, Color color) {
    return Card(
      color: color.withValues(alpha: 0.15),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: color,
              child: const Text('🐾'),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: const TextStyle(
                          fontSize: 14, color: Colors.black87)),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ManageDogsPage extends StatefulWidget {
  final List<String> dogs;
  final void Function(String dogName) onAddDog;
  final void Function(String dogName) onRemoveDog;

  const ManageDogsPage({
    super.key,
    required this.dogs,
    required this.onAddDog,
    required this.onRemoveDog,
  });

  @override
  State<ManageDogsPage> createState() => _ManageDogsPageState();
}

class _ManageDogsPageState extends State<ManageDogsPage> {
  final TextEditingController _dogController = TextEditingController();
  String? _errorText;

  BannerAd? _bannerAd;
  bool _isAdLoaded = false;

  @override
  void initState() {
    super.initState();

    _bannerAd = BannerAd(
      adUnitId: "ca-app-pub-3940256099942544/6300978111", // test ad
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          setState(() {
            _isAdLoaded = true;
          });
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
        },
      ),
    );

    _bannerAd!.load();
  }

  @override
  void dispose() {
    _dogController.dispose();
    _bannerAd?.dispose();
    super.dispose();
  }

  void _addDog() {
    final name = _dogController.text.trim();
    if (name.isEmpty) {
      setState(() {
        _errorText = 'Enter a dog name';
      });
      return;
    }
    if (widget.dogs.contains(name)) {
      setState(() {
        _errorText = 'Dog already exists';
      });
      return;
    }
    widget.onAddDog(name);
    _dogController.clear();
    setState(() {
      _errorText = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Pups')),

      body: Column(
        children: [

          Expanded(
            child: Stack(
              children: [

                // Background gradient
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.purple.shade50,
                        Colors.blue.shade100,
                        Colors.orange.shade50,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                ),

                // Paw emoji
                Positioned(
                  top: 60,
                  left: 20,
                  child: Opacity(
                    opacity: 0.25,
                    child: Text('🐾', style: TextStyle(fontSize: 120)),
                  ),
                ),

                // Dog emoji
                Positioned(
                  bottom: 40,
                  right: 10,
                  child: Opacity(
                    opacity: 0.25,
                    child: Text('🐶', style: TextStyle(fontSize: 140)),
                  ),
                ),

                // Main content
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Add or remove pups here.',
                          style: TextStyle(fontSize: 16),
                        ),
                        const SizedBox(height: 16),

                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _dogController,
                                decoration: InputDecoration(
                                  labelText: 'New pup name',
                                  errorText: _errorText,
                                  border: const OutlineInputBorder(),
                                ),
                                onSubmitted: (_) => _addDog(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              onPressed: _addDog,
                              child: const Text('Add'),
                            ),
                          ],
                        ),

                        const SizedBox(height: 24),
                        const Text(
                          'Your pups',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 12),

                        Expanded(
                          child: ListView.builder(
                            itemCount: widget.dogs.length,
                            itemBuilder: (context, index) {
                              final dogName = widget.dogs[index];
                              return Card(
                                color: Colors.white.withValues(alpha: 0.92),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: ListTile(
                                  title: Text(dogName),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.delete_outline),
                                    onPressed: widget.dogs.length <= 1
                                        ? null
                                        : () async {
                                            final confirmed =
                                                await showDialog<bool>(
                                              context: context,
                                              builder: (context) =>
                                                  AlertDialog(
                                                title: const Text('Delete Pup?'),
                                                content: Text(
                                                    'Delete "$dogName" and all its records?'),
                                                actions: [
                                                  TextButton(
                                                    onPressed: () =>
                                                        Navigator.pop(
                                                            context, false),
                                                    child:
                                                        const Text('Cancel'),
                                                  ),
                                                  TextButton(
                                                    onPressed: () =>
                                                        Navigator.pop(
                                                            context, true),
                                                    child:
                                                        const Text('Delete'),
                                                  ),
                                                ],
                                              ),
                                            );

                                            if (confirmed == true) {
                                              widget.onRemoveDog(dogName);
                                              setState(() {});
                                            }
                                          },
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ✅ Banner ad (correct placement)
          if (_isAdLoaded)
            SizedBox(
              height: _bannerAd!.size.height.toDouble(),
              child: AdWidget(ad: _bannerAd!),
            ),
        ],
      ),
    );
  }
}

class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {

  BannerAd? _bannerAd;
  bool _isAdLoaded = false;

  @override
  void initState() {
    super.initState();

    _bannerAd = BannerAd(
      adUnitId: "ca-app-pub-3940256099942544/6300978111", // test ad
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          setState(() {
            _isAdLoaded = true;
          });
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
        },
      ),
    );

    _bannerAd!.load();
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('About')),

      body: Column(
        children: [

          Expanded(
            child: Stack(
              children: [

                // Background gradient
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.blue.shade50,
                        Colors.purple.shade50,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                ),

                // Content
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: SingleChildScrollView(
                      child: const Text(
                        'No Pee, No Poo is a simple app to help you track your dog\'s accidents.\n\n\n\n'
                        'No Pee, No Poo is designed to be easy to use and focuses on the essentials: logging accidents, viewing stats, and keeping track of your pup\'s progress.\n\n\n\n'
                        'The app is developed by DD, a dog lover with two dachshunds named Arty and Dave who inspired this app.',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),

                // Paw emoji
                Positioned(
                  top: 90,
                  left: 20,
                  child: Opacity(
                    opacity: 0.25,
                    child: Text('🐾', style: TextStyle(fontSize: 120)),
                  ),
                ),

                // Dog emoji
                Positioned(
                  bottom: 30,
                  right: 10,
                  child: Opacity(
                    opacity: 0.25,
                    child: Text('🐶', style: TextStyle(fontSize: 140)),
                  ),
                ),
              ],
            ),
          ),

          // ✅ Banner ad at bottom
          if (_isAdLoaded)
            SizedBox(
              height: _bannerAd!.size.height.toDouble(),
              child: AdWidget(ad: _bannerAd!),
            ),
        ],
      ),
    );
  }
}

class PrivacyPolicyPage extends StatefulWidget {
  const PrivacyPolicyPage({super.key});

  @override
  State<PrivacyPolicyPage> createState() => _PrivacyPolicyPageState();
}

class _PrivacyPolicyPageState extends State<PrivacyPolicyPage> {

  BannerAd? _bannerAd;
  bool _isAdLoaded = false;

  @override
  void initState() {
    super.initState();

    _bannerAd = BannerAd(
      adUnitId: "ca-app-pub-3940256099942544/6300978111", // test ad
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          setState(() {
            _isAdLoaded = true;
          });
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
        },
      ),
    );

    _bannerAd!.load();
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy Policy')),

      body: Column(
        children: [

          Expanded(
            child: Stack(
              children: [
                // Background gradient
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.purple.shade50,
                        Colors.blue.shade100,
                        Colors.orange.shade50,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                ),

                // Paw emoji
                Positioned(
                  top: 80,
                  left: 20,
                  child: Opacity(
                    opacity: 0.25,
                    child: Text('🐾', style: TextStyle(fontSize: 120)),
                  ),
                ),

                // Dog emoji
                Positioned(
                  bottom: 40,
                  right: 10,
                  child: Opacity(
                    opacity: 0.25,
                    child: Text('🐶', style: TextStyle(fontSize: 140)),
                  ),
                ),

                // Content
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: SingleChildScrollView(
                      child: Card(
                        color: Colors.white.withValues(alpha: 0.92),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                            'Privacy matters. This app stores your dog names and accident counts locally on your device. '
                            'No data is shared or uploaded anywhere. If you want to clear your history, use the app settings or uninstall the app.',
                            style: TextStyle(fontSize: 16),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ✅ Banner ad at bottom
          if (_isAdLoaded)
            SizedBox(
              height: _bannerAd!.size.height.toDouble(),
              child: AdWidget(ad: _bannerAd!),
            ),
        ],
      ),
    );
  }
}

class SupportPage extends StatefulWidget {
  const SupportPage({super.key});

  @override
  State<SupportPage> createState() => _SupportPageState();
}

class _SupportPageState extends State<SupportPage> {

  final InAppPurchase _iap = InAppPurchase.instance;

  bool _available = false;

  StreamSubscription<List<PurchaseDetails>>? _subscription;

  @override
  void initState() {
    super.initState();

    // ✅ Delay IAP init until UI is ready
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _safeInitIAP();
    });
  }

  // ✅ SAFE INITIALISATION
  Future<void> _safeInitIAP() async {
    try {
      final available = await _iap.isAvailable();

      if (!mounted) return;

      setState(() {
        _available = available;
      });

      _subscription = _iap.purchaseStream.listen(
        (purchases) {
          _handlePurchases(purchases);
        },
        onError: (error) {
          debugPrint("IAP error: $error"); // ✅ no print()
        },
      );

    } catch (e) {
      debugPrint("IAP init failed: $e"); // ✅ no print()
    }
  }

  // ✅ BUY DONATION
  Future<void> _buyDonation(String productId) async {
    final response = await _iap.queryProductDetails({productId});

    if (!mounted) return;

    if (response.productDetails.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Donations not available yet')),
      );
      return; // ✅ IMPORTANT FIX
    }

    final productDetails = response.productDetails.first;

    final purchaseParam = PurchaseParam(productDetails: productDetails);

    _iap.buyConsumable(purchaseParam: purchaseParam);
  }

  // ✅ HANDLE PURCHASES
  void _handlePurchases(List<PurchaseDetails> purchases) {
    for (final purchase in purchases) {

      if (purchase.status == PurchaseStatus.purchased) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Thank you for your support! 🐶'),
          ),
        );
      }

      if (purchase.status == PurchaseStatus.error) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Purchase failed'),
          ),
        );
      }

      // ✅ REQUIRED BY GOOGLE
      if (purchase.pendingCompletePurchase) {
        _iap.completePurchase(purchase);
      }
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Support the App')),

      body: Stack(
        children: [
          // Background
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.purple.shade50,
                  Colors.blue.shade100,
                  Colors.orange.shade50,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),

          // Paw emoji
          Positioned(
            top: 80,
            left: 20,
            child: Opacity(
              opacity: 0.25,
              child: Text('🐾', style: TextStyle(fontSize: 120)),
            ),
          ),

          // Dog emoji
          Positioned(
            bottom: 40,
            right: 10,
            child: Opacity(
              opacity: 0.25,
              child: Text('🐶', style: TextStyle(fontSize: 140)),
            ),
          ),

          // Content
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    "Support Dev's Pups 🐾",
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 16),

                  const Text(
                    "If this app has helped you and your pup, you can support development with a small donation.\n\n"
                    "(This goes towards treats for Arty and Dave 🐶)",
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18),
                  ),

                  const SizedBox(height: 32),

                  ElevatedButton(
                    onPressed: _available
                        ? () => _buyDonation('donate_1')
                        : null,
                    child: const Text('💙 Donate £0.99'),
                  ),

                  const SizedBox(height: 12),

                  ElevatedButton(
                    onPressed: _available
                        ? () => _buyDonation('donate_3')
                        : null,
                    child: const Text('💙 Donate £2.99'),
                  ),

                  const SizedBox(height: 12),

                  ElevatedButton(
                    onPressed: _available
                        ? () => _buyDonation('donate_5')
                        : null,
                    child: const Text('💙 Donate £4.99'),
                  ),

                  const SizedBox(height: 16),

                  if (!_available)
                    const Text(
                      'Donations unavailable (store not ready yet)',
                      style: TextStyle(fontSize: 14, color: Colors.grey),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}