import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import 'package:adhan/adhan.dart';
import 'package:intl/intl.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

final FlutterLocalNotificationsPlugin notificationsPlugin =
    FlutterLocalNotificationsPlugin();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tz.initializeTimeZones();
  const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
  const iosSettings = DarwinInitializationSettings();
  await notificationsPlugin.initialize(
    const InitializationSettings(android: androidSettings, iOS: iosSettings),
  );
  runApp(const IslamiRehberApp());
}

class IslamiRehberApp extends StatelessWidget {
  const IslamiRehberApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'İslami Rehber',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F6B4E)),
        useMaterial3: true,
      ),
      home: const AnaSayfa(),
    );
  }
}

class AnaSayfa extends StatefulWidget {
  const AnaSayfa({super.key});

  @override
  State<AnaSayfa> createState() => _AnaSayfaState();
}

class _AnaSayfaState extends State<AnaSayfa> {
  int _seciliSekme = 0;

  final List<Widget> _ekranlar = const [
    NamazVakitleriEkrani(),
    SureListesiEkrani(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _ekranlar[_seciliSekme],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _seciliSekme,
        onDestinationSelected: (index) => setState(() => _seciliSekme = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.access_time), label: 'Namaz Vakitleri'),
          NavigationDestination(icon: Icon(Icons.menu_book), label: 'Kur\'an-ı Kerim'),
        ],
      ),
    );
  }
}

class NamazVakitleriEkrani extends StatefulWidget {
  const NamazVakitleriEkrani({super.key});

  @override
  State<NamazVakitleriEkrani> createState() => _NamazVakitleriEkraniState();
}

class _NamazVakitleriEkraniState extends State<NamazVakitleriEkrani> {
  PrayerTimes? _prayerTimes;
  String _durum = 'Konum alınıyor...';
  bool _bildirimAktif = true;

  @override
  void initState() {
    super.initState();
    _vakitleriHesapla();
  }

  Future<void> _vakitleriHesapla() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      Position pos = await Geolocator.getCurrentPosition();

      final coordinates = Coordinates(pos.latitude, pos.longitude);
      final params = CalculationMethod.turkey.getParameters();
      params.madhab = Madhab.hanafi;

      final prayerTimes = PrayerTimes(
        coordinates,
        DateComponents.from(DateTime.now()),
        params,
      );

      setState(() => _prayerTimes = prayerTimes);
      if (_bildirimAktif) _bildirimleriKur(prayerTimes);
    } catch (e) {
      setState(() => _durum = 'Konum izni gerekli: $e');
    }
  }

  Future<void> _bildirimleriKur(PrayerTimes pt) async {
    final vakitler = {
      1: {'ad': 'İmsak / Sabah', 'zaman': pt.fajr},
      2: {'ad': 'Öğle', 'zaman': pt.dhuhr},
      3: {'ad': 'İkindi', 'zaman': pt.asr},
      4: {'ad': 'Akşam', 'zaman': pt.maghrib},
      5: {'ad': 'Yatsı', 'zaman': pt.isha},
    };

    for (final entry in vakitler.entries) {
      final zaman = entry.value['zaman'] as DateTime;
      if (zaman.isAfter(DateTime.now())) {
        await notificationsPlugin.zonedSchedule(
          entry.key,
          '${entry.value['ad']} Vakti',
          '${entry.value['ad']} namazı vakti girdi.',
          tz.TZDateTime.from(zaman, tz.local),
          const NotificationDetails(
            android: AndroidNotificationDetails(
              'namaz_vakitleri',
              'Namaz Vakitleri',
              importance: Importance.max,
              priority: Priority.high,
            ),
            iOS: DarwinNotificationDetails(),
          ),
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final format = DateFormat('HH:mm');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Namaz Vakitleri'),
        actions: [
          IconButton(
            icon: Icon(_bildirimAktif ? Icons.notifications_active : Icons.notifications_off),
            onPressed: () {
              setState(() => _bildirimAktif = !_bildirimAktif);
              if (_bildirimAktif && _prayerTimes != null) {
                _bildirimleriKur(_prayerTimes!);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Namaz vakti bildirimleri kuruldu')),
                );
              }
            },
          )
        ],
      ),
      body: _prayerTimes == null
          ? Center(child: Text(_durum))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _vakitKarti('İmsak', format.format(_prayerTimes!.fajr)),
                _vakitKarti('Güneş', format.format(_prayerTimes!.sunrise)),
                _vakitKarti('Öğle', format.format(_prayerTimes!.dhuhr)),
                _vakitKarti('İkindi', format.format(_prayerTimes!.asr)),
                _vakitKarti('Akşam', format.format(_prayerTimes!.maghrib)),
                _vakitKarti('Yatsı', format.format(_prayerTimes!.isha)),
              ],
            ),
    );
  }

  Widget _vakitKarti(String ad, String saat) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: const Icon(Icons.mosque, color: Color(0xFF0F6B4E)),
        title: Text(ad, style: const TextStyle(fontWeight: FontWeight.bold)),
        trailing: Text(saat, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

class SureListesiEkrani extends StatelessWidget {
  const SureListesiEkrani({super.key});

  Future<List<dynamic>> _sureleriGetir() async {
    final res = await http.get(Uri.parse('https://api.alquran.cloud/v1/surah'));
    return json.decode(res.body)['data'];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Kur\'an-ı Kerim (114 Sure)')),
      body: FutureBuilder<List<dynamic>>(
        future: _sureleriGetir(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final sureler = snapshot.data!;
          return ListView.builder(
            itemCount: sureler.length,
            itemBuilder: (context, index) {
              final sure = sureler[index];
              return ListTile(
                leading: CircleAvatar(child: Text('${sure['number']}')),
                title: Text(sure['englishName']),
                subtitle: Text('${sure['numberOfAyahs']} Ayet'),
                trailing: Text(sure['name'], style: const TextStyle(fontSize: 18)),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SureDetayEkrani(
                      sureNo: sure['number'],
                      sureAdi: sure['englishName'],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class SureDetayEkrani extends StatelessWidget {
  final int sureNo;
  final String sureAdi;

  const SureDetayEkrani({super.key, required this.sureNo, required this.sureAdi});

  Future> _ayetleriGetir() async {
    final url =
        'https://api.alquran.cloud/v1/surah/$sureNo/editions/quran-uthmani,tr.transliteration,tr.diyanet';
    final res = await http.get(Uri.parse(url));
    final data = json.decode(res.body)['data'];
    return {
      'arapca': data[0]['ayahs'],
      'okunus': data[1]['ayahs'],
      'meal': data[2]['ayahs'],
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(sureAdi)),
      body: FutureBuilder>(
        future: _ayetleriGetir(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final arapca = snapshot.data!['arapca'];
          final okunus = snapshot.data!['okunus'];
          final meal = snapshot.data!['meal'];

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: arapca.length,
            separatorBuilder: (_, __) => const Divider(height: 24),
            itemBuilder: (context, i) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${arapca[i]['text']} ﴿${arapca[i]['numberInSurah']}﴾',
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 24, height: 1.8),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Okunuşu: ${okunus[i]['text']}',
                    style: TextStyle(
                      fontSize: 14,
                      fontStyle: FontStyle.italic,
                      color: Colors.teal.shade800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Anlamı: ${meal[i]['text']}',
                    style: const TextStyle(fontSize: 15),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
