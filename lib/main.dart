import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import 'package:adhan/adhan.dart';
import 'package:intl/intl.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:audioplayers/audioplayers.dart';
import 'package:sensors_plus/sensors_plus.dart';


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
  final androidImpl = notificationsPlugin.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  await androidImpl?.requestNotificationsPermission();
  await androidImpl?.requestExactAlarmsPermission();
  runApp(const HuzurVaktiApp());
}

class HuzurVaktiApp extends StatefulWidget {
  const HuzurVaktiApp({super.key});

  @override
  State<HuzurVaktiApp> createState() => _HuzurVaktiAppState();
}

class _HuzurVaktiAppState extends State<HuzurVaktiApp> {
  bool _karanlikMod = true;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Huzur Vakti',
      debugShowCheckedModeBanner: false,
      themeMode: _karanlikMod ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(
        brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFF3F6F4),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0E6045),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF121513),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0E6045),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: AnaSayfa(
        karanlikMod: _karanlikMod,
        onTemaDegistir: () => setState(() => _karanlikMod = !_karanlikMod),
      ),
    );
  }
}

class AnaSayfa extends StatefulWidget {
  final bool karanlikMod;
  final VoidCallback onTemaDegistir;

  const AnaSayfa({
    super.key,
    required this.karanlikMod,
    required this.onTemaDegistir,
  });

  @override
  State<AnaSayfa> createState() => _AnaSayfaState();
}

class _AnaSayfaState extends State<AnaSayfa> {
  int _seciliSekme = 0;

  @override
  Widget build(BuildContext context) {
    final ekranlar = [
      HuzurAnaEkran(
        karanlikMod: widget.karanlikMod,
        onTemaDegistir: widget.onTemaDegistir,
      ),
      const SureListesiEkrani(),
      const KibleEkrani(),
      const BilgiYarismasiEkrani(),
      const DualarEkrani(),
    ];

    return Scaffold(
      body: ekranlar[_seciliSekme],
      bottomNavigationBar: NavigationBar(
        backgroundColor: widget.karanlikMod ? const Color(0xFF181C1A) : Colors.white,
        indicatorColor: const Color(0xFF0E6045).withOpacity(0.25),
        selectedIndex: _seciliSekme,
        onDestinationSelected: (i) => setState(() => _seciliSekme = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Ana Sayfa'),
          NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: 'Kur\'an'),
          NavigationDestination(icon: Icon(Icons.explore_outlined), selectedIcon: Icon(Icons.explore), label: 'Kıble'),
          NavigationDestination(icon: Icon(Icons.quiz_outlined), selectedIcon: Icon(Icons.quiz), label: 'Yarışma'),
          NavigationDestination(icon: Icon(Icons.favorite_border), selectedIcon: Icon(Icons.favorite), label: 'Dualar'),
        ],
      ),
    );
  }
}
class HuzurAnaEkran extends StatefulWidget {
  final bool karanlikMod;
  final VoidCallback onTemaDegistir;

  const HuzurAnaEkran({
    super.key,
    required this.karanlikMod,
    required this.onTemaDegistir,
  });

  @override
  State<HuzurAnaEkran> createState() => _HuzurAnaEkranState();
}

class _HuzurAnaEkranState extends State<HuzurAnaEkran> {
  PrayerTimes? _prayerTimes;
  String _sehir = 'İstanbul';
  bool _bildirimAktif = true;
  Timer? _sayacTimer;
  String _kalanSure = '00:00:00';
  String _siradakiVakitAdi = 'İmsak';
  String _gununAyeti = 'Şüphesiz güçlükle beraber bir kolaylık vardır. (İnşirah, 5)';
  String _gununAyetiArapca = 'فَإِنَّ مَعَ الْعُسْرِ يُسْرًا';
  bool _ayetYukleniyor = false;

  final Map<String, bool> _namazTakibi = {
    'Sabah': false,
    'Öğle': false,
    'İkindi': false,
    'Akşam': false,
    'Yatsı': false,
  };

    @override
  void initState() {
    super.initState();
    _vakitleriHesapla(41.0082, 28.9784, 'İstanbul');
    _sayacTimer = Timer.periodic(const Duration(seconds: 1), (_) => _geriSayimGuncelle());
    Future.delayed(const Duration(seconds: 2), () async {
      try {
        tz.initializeTimeZones();
        const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
        await notificationsPlugin.initialize(const InitializationSettings(android: androidSettings));
        final androidImpl = notificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await androidImpl?.requestNotificationsPermission();
      } catch (_) {}
      _gpsKonumAl();
      _rastgeleAyetGetir();
    });
  }

  @override
  void dispose() {
    _sayacTimer?.cancel();
    super.dispose();
  }

  Future<void> _rastgeleAyetGetir() async {
    setState(() => _ayetYukleniyor = true);
    try {
      final ayetNo = Random().nextInt(6236) + 1;
      final url = 'https://api.alquran.cloud/v1/ayah/$ayetNo/editions/quran-uthmani,tr.diyanet';
      final res = await http.get(Uri.parse(url));
      final data = json.decode(res.body)['data'];
      final arapca = data[0]['text'];
      final meal = data[1]['text'];
      final sureAd = data[1]['surah']['englishName'];
      final no = data[1]['numberInSurah'];
      final tamMetin = '$meal ($sureAd, $no)';

      if (mounted) {
        setState(() {
          _gununAyetiArapca = arapca;
          _gununAyeti = tamMetin;
          _ayetYukleniyor = false;
        });
      }
      
    } catch (_) {
      if (mounted) setState(() => _ayetYukleniyor = false);
    }
  }

  Future<void> _gpsKonumAl() async {
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.whileInUse || perm == LocationPermission.always) {
        Position pos = await Geolocator.getCurrentPosition();
        _vakitleriHesapla(pos.latitude, pos.longitude, 'GPS Konum');
      }
    } catch (_) {}
  }

  void _vakitleriHesapla(double lat, double lon, String konumAdi) {
    final coordinates = Coordinates(lat, lon);
    final params = CalculationMethod.turkey.getParameters();
    params.madhab = Madhab.hanafi;
    final pt = PrayerTimes(coordinates, DateComponents.from(DateTime.now()), params);
    setState(() {
      _prayerTimes = pt;
      _sehir = konumAdi;
    });
    _geriSayimGuncelle();
    if (_bildirimAktif) _bildirimleriKur(pt);
  }
      void _geriSayimGuncelle() {
    if (_prayerTimes == null) return;
    final simdi = DateTime.now();
    final pt = _prayerTimes!;
    DateTime hedef;
    String ad;

    if (simdi.isBefore(pt.fajr)) {
      hedef = pt.fajr;
      ad = 'İmsak';
    } else if (simdi.isBefore(pt.sunrise)) {
      hedef = pt.sunrise;
      ad = 'Güneş';
    } else if (simdi.isBefore(pt.dhuhr)) {
      hedef = pt.dhuhr;
      ad = 'Öğle';
    } else if (simdi.isBefore(pt.asr)) {
      hedef = pt.asr;
      ad = 'İkindi';
    } else if (simdi.isBefore(pt.maghrib)) {
      hedef = pt.maghrib;
      ad = 'Akşam';
    } else if (simdi.isBefore(pt.isha)) {
      hedef = pt.isha;
      ad = 'Yatsı';
    } else {
      hedef = pt.fajr.add(const Duration(days: 1));
      ad = 'İmsak';
    }

    final fark = hedef.difference(simdi);
    final saat = fark.inHours.toString().padLeft(2, '0');
    final dk = (fark.inMinutes % 60).toString().padLeft(2, '0');
    final sn = (fark.inSeconds % 60).toString().padLeft(2, '0');

    if (mounted) {
      setState(() {
        _siradakiVakitAdi = ad;
        _kalanSure = '$saat:$dk:$sn';
      });
    }
  }

    Future<void> _bildirimleriKur(PrayerTimes pt) async {
    try {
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
              android: AndroidNotificationDetails('namaz', 'Namaz Vakitleri',
                  importance: Importance.max, priority: Priority.high),
              iOS: DarwinNotificationDetails(),
            ),
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
          );
        }
      }
    } catch (_) {}
    }

  @override
  Widget build(BuildContext context) {
    final format = DateFormat('HH:mm');
    final kilinanSayisi = _namazTakibi.values.where((v) => v).length;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                const CircleAvatar(
                  backgroundColor: Color(0xFF0E6045),
                  child: Icon(Icons.nightlight_round, color: Color(0xFF4ADE80)),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Huzur Vakti', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      Text('İbadet, Kur\'an & İlim', style: TextStyle(fontSize: 12, color: Colors.grey)),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  onPressed: () {
                    setState(() => _bildirimAktif = !_bildirimAktif);
                    if (_bildirimAktif && _prayerTimes != null) _bildirimleriKur(_prayerTimes!);
                  },
                  icon: Icon(_bildirimAktif ? Icons.notifications_active : Icons.notifications_off,
                      color: const Color(0xFF4ADE80)),
                ),
                const SizedBox(width: 6),
                IconButton.filledTonal(
                  onPressed: widget.onTemaDegistir,
                  icon: Icon(widget.karanlikMod ? Icons.light_mode : Icons.dark_mode),
                ),
              ],
            ),
            const SizedBox(height: 14),
                          Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF0E684B), Color(0xFF094733)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.location_on, color: Color(0xFF6EE7B7), size: 18),
                          const SizedBox(width: 6),
                          Text(_sehir, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      InkWell(
                        onTap: _gpsKonumAl,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text('GPS Konum', style: TextStyle(color: Colors.white, fontSize: 12)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Sıradaki Vakit: $_siradakiVakitAdi',
                      style: const TextStyle(color: Color(0xFF4ADE80), fontWeight: FontWeight.bold)),
                  Text(_kalanSure,
                      style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.bold, letterSpacing: 2)),
                  const SizedBox(height: 14),
                  if (_prayerTimes != null)
                    GridView.count(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisCount: 3,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 1.35,
                      children: [
                        _vakitKutu('İmsak', format.format(_prayerTimes!.fajr), _siradakiVakitAdi == 'İmsak'),
                        _vakitKutu('Güneş', format.format(_prayerTimes!.sunrise), _siradakiVakitAdi == 'Güneş'),
                        _vakitKutu('Öğle', format.format(_prayerTimes!.dhuhr), _siradakiVakitAdi == 'Öğle'),
                        _vakitKutu('İkindi', format.format(_prayerTimes!.asr), _siradakiVakitAdi == 'İkindi'),
                        _vakitKutu('Akşam', format.format(_prayerTimes!.maghrib), _siradakiVakitAdi == 'Akşam'),
                        _vakitKutu('Yatsı', format.format(_prayerTimes!.isha), _siradakiVakitAdi == 'Yatsı'),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: widget.karanlikMod ? const Color(0xFF1A1E1C) : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFD9A74A).withOpacity(0.5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Günün Ayeti (Widget)',
                          style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFD9A74A))),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0E6045),
                          foregroundColor: Colors.white,
                        ),
                        onPressed: _ayetYukleniyor ? null : _rastgeleAyetGetir,
                        icon: const Icon(Icons.casino, size: 16),
                        label: Text(_ayetYukleniyor ? 'Çekiliyor...' : 'Rastgele Ayet Çek', style: const TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(_gununAyetiArapca, textAlign: TextAlign.right, style: const TextStyle(fontSize: 20)),
                  const SizedBox(height: 6),
                  Text(_gununAyeti, style: const TextStyle(fontSize: 14)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: widget.karanlikMod ? const Color(0xFF1A1E1C) : Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Bugünkü Namaz Takibi', style: TextStyle(fontWeight: FontWeight.bold)),
                      Text('$kilinanSayisi/5', style: const TextStyle(color: Color(0xFF4ADE80), fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: _namazTakibi.keys.map((vakit) {
                      final kilindi = _namazTakibi[vakit]!;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _namazTakibi[vakit] = !kilindi),
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: kilindi ? const Color(0xFF0E6045) : Colors.grey.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Center(
                              child: Text(vakit,
                                  style: TextStyle(fontSize: 12, color: kilindi ? Colors.white : null)),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _vakitKutu(String ad, String saat, bool aktif) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: aktif ? const Color(0xFFD9A74A) : Colors.black.withOpacity(0.22),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(ad, style: const TextStyle(color: Colors.white, fontSize: 12)),
          Text(saat, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
class SureListesiEkrani extends StatelessWidget {
  const SureListesiEkrani({super.key});

  Future _sureleriGetir() async {
    final res = await http.get(Uri.parse('https://api.alquran.cloud/v1/surah'));
    return json.decode(res.body)['data'];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Kur\'an-ı Kerim (Kelime Takip)')),
      body: FutureBuilder(
        future: _sureleriGetir(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final sureler = snapshot.data as List;
          return ListView.builder(
            itemCount: sureler.length,
            itemBuilder: (context, index) {
              final sure = sureler[index];
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: const Color(0xFF0E6045),
                  foregroundColor: Colors.white,
                  child: Text('${sure['number']}'),
                ),
                title: Text(sure['englishName'], style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${sure['numberOfAyahs']} Ayet • Kelime Kelime Takip'),
                trailing: Text(sure['name'], style: const TextStyle(fontSize: 19, color: Color(0xFF4ADE80))),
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

class SureDetayEkrani extends StatefulWidget {
  final int sureNo;
  final String sureAdi;

  const SureDetayEkrani({super.key, required this.sureNo, required this.sureAdi});

  @override
  State<SureDetayEkrani> createState() => _SureDetayEkraniState();
}

class _SureDetayEkraniState extends State<SureDetayEkrani> {
  final AudioPlayer _player = AudioPlayer();
  List _ayetler = [];
  bool _yukleniyor = true;
  int _calinanAyet = -1;
  int _aktifKelimeIndex = -1;
  bool _oynatiliyor = false;
  Timer? _kelimeTimer;

  @override
  void initState() {
    super.initState();
    _ayetleriYukle();
    _player.onPlayerComplete.listen((_) {
      _kelimeTimer?.cancel();
      if (_oynatiliyor && _calinanAyet + 1 < _ayetler.length) {
        _ayetiOynat(_calinanAyet + 1);
      } else {
        if (mounted) {
          setState(() {
            _oynatiliyor = false;
            _aktifKelimeIndex = -1;
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _kelimeTimer?.cancel();
    _player.stop();
    _player.dispose();
    super.dispose();
  }

  Future<void> _ayetleriYukle() async {
    final url =
        'https://api.alquran.cloud/v1/surah/${widget.sureNo}/editions/ar.alafasy,tr.transliteration,tr.diyanet';
    final res = await http.get(Uri.parse(url));
    final data = json.decode(res.body)['data'];
    final arapca = data[0]['ayahs'] as List;
    final okunus = data[1]['ayahs'] as List;
    final meal = data[2]['ayahs'] as List;

    final birlesik = [];
    for (int i = 0; i < arapca.length; i++) {
      final kelimeler = (arapca[i]['text'] as String).split(' ');
      birlesik.add({
        'no': arapca[i]['numberInSurah'],
        'audio': arapca[i]['audio'],
        'kelimeler': kelimeler,
        'okunus': okunus[i]['text'],
        'meal': meal[i]['text'],
      });
    }
    if (mounted) {
      setState(() {
        _ayetler = birlesik;
        _yukleniyor = false;
      });
    }
  }

  Future<void> _ayetiOynat(int index) async {
    _kelimeTimer?.cancel();
    final ayet = _ayetler[index];
    final kelimeler = ayet['kelimeler'] as List;
    setState(() {
      _calinanAyet = index;
      _aktifKelimeIndex = 0;
      _oynatiliyor = true;
    });

    await _player.play(UrlSource(ayet['audio']));
    final sure = await _player.getDuration();
    final toplamMs = (sure != null && sure.inMilliseconds > 500)
        ? sure.inMilliseconds
        : (kelimeler.length * 650);
    final adimMs = (toplamMs / kelimeler.length).round();

    _kelimeTimer = Timer.periodic(Duration(milliseconds: adimMs), (t) {
      if (!mounted || !_oynatiliyor) {
        t.cancel();
        return;
      }
      if (_aktifKelimeIndex + 1 < kelimeler.length) {
        setState(() => _aktifKelimeIndex++);
      } else {
        t.cancel();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.sureAdi),
        actions: [
          if (!_yukleniyor)
            IconButton.filled(
              style: IconButton.styleFrom(backgroundColor: const Color(0xFF0E6045)),
              icon: Icon(_oynatiliyor ? Icons.pause : Icons.play_arrow, color: Colors.white),
              onPressed: () async {
                if (_oynatiliyor) {
                  await _player.pause();
                  _kelimeTimer?.cancel();
                  setState(() => _oynatiliyor = false);
                } else {
                  _ayetiOynat(_calinanAyet == -1 ? 0 : _calinanAyet);
                }
              },
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: _yukleniyor
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.all(14),
              itemCount: _ayetler.length,
              itemBuilder: (context, i) {
                final ayet = _ayetler[i];
                final aktifAyet = i == _calinanAyet;
                final kelimeler = ayet['kelimeler'] as List;

                return GestureDetector(
                  onTap: () => _ayetiOynat(i),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: aktifAyet ? const Color(0xFF0E6045).withOpacity(0.2) : Theme.of(context).cardColor,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: aktifAyet ? const Color(0xFFD9A74A) : Colors.grey.withOpacity(0.2),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                         alignment: Alignment.centerRight,
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: List.generate(kelimeler.length, (kIdx) {
                              final seciliKelime = aktifAyet && kIdx == _aktifKelimeIndex;
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: seciliKelime ? const Color(0xFFD9A74A) : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  kelimeler[kIdx],
                                  style: TextStyle(
                                    fontSize: 24,
                                    color: seciliKelime ? Colors.black : null,
                                    fontWeight: seciliKelime ? FontWeight.bold : FontWeight.normal,
                                  ),
                                ),
                              );
                            }),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text('Okunuşu: ${ayet['okunus']}',
                            style: const TextStyle(fontStyle: FontStyle.italic, color: Color(0xFF4ADE80))),
                        const SizedBox(height: 4),
                        Text('Anlamı: ${ayet['meal']}'),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
class KibleEkrani extends StatefulWidget {
  const KibleEkrani({super.key});

  @override
  State<KibleEkrani> createState() => _KibleEkraniState();
}

class _KibleEkraniState extends State<KibleEkrani> {
  double _pusulaAcisi = 0;
  bool _sensorVar = true;
  StreamSubscription<MagnetometerEvent>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = magnetometerEventStream().listen(
      (MagnetometerEvent event) {
        final radyan = atan2(event.y, event.x);
        var derece = radyan * (180 / pi);
        if (derece < 0) derece += 360;
        if (mounted) {
          setState(() {
            _pusulaAcisi = derece;
            _sensorVar = true;
          });
        }
      },
      onError: (_) {
        if (mounted) setState(() => _sensorVar = false);
      },
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kibleFark = (151 - _pusulaAcisi) * (pi / 180);
    final hizali = ((_pusulaAcisi - 151).abs() < 10) || ((_pusulaAcisi - 151).abs() > 350);

    return Scaffold(
      appBar: AppBar(title: const Text('Kıble Pusulası')),
      body: Center(
        child: !_sensorVar
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Cihazınızda manyetik pusula sensörü bulunamadı. Kıble açısı Türkiye için 151° Güneydoğu yönüdür.',
                  textAlign: TextAlign.center,
                ),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    hizali ? 'KIBLE YÖNÜ DOĞRU' : 'Telefonu Kabe Simgesine Çevirin',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: hizali ? const Color(0xFF4ADE80) : const Color(0xFFD9A74A),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Mevcut Açı: ${_pusulaAcisi.toStringAsFixed(0)}°  |  Hedef Kıble: 151°',
                    style: const TextStyle(color: Colors.grey),
                  ),
                  const SizedBox(height: 30),
                  Transform.rotate(
                    angle: kibleFark,
                    child: Container(
                      width: 240,
                      height: 240,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: hizali ? const Color(0xFF4ADE80) : const Color(0xFFD9A74A),
                          width: 6,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.navigation,
                            size: 74,
                            color: hizali ? const Color(0xFF4ADE80) : const Color(0xFFD9A74A),
                          ),
                          const SizedBox(height: 10),
                          const Text('KABE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'Kalibrasyon için telefonu havada 8 çizerek hareket ettirin.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
      ),
    );
  }
}

class BilgiYarismasiEkrani extends StatefulWidget {
  const BilgiYarismasiEkrani({super.key});

  @override
  State<BilgiYarismasiEkrani> createState() => _BilgiYarismasiEkraniState();
}

class _BilgiYarismasiEkraniState extends State<BilgiYarismasiEkrani> {
  final List _sorular = const [
    {
      'soru': 'Kur\'an-ı Kerim\'de toplam kaç sure vardır?',
      'secenekler': ['110', '114', '120', '99'],
      'dogru': 1,
    },
    {
      'soru': 'Kur\'an-ı Kerim\'in kalbi olarak nitelendirilen sure hangisidir?',
      'secenekler': ['Fatiha', 'İhlas', 'Yasin', 'Mülk'],
      'dogru': 2,
    },
    {
      'soru': 'İslam\'ın şartı kaçtır?',
      'secenekler': ['5', '6', '4', '7'],
      'dogru': 0,
    },
    {
      'soru': 'Hicri takvimin ilk ayı hangisidir?',
      'secenekler': ['Ramazan', 'Recep', 'Muharrem', 'Şaban'],
      'dogru': 2,
    },
    {
      'soru': 'Kur\'an-ı Kerim\'de ismi en çok geçen peygamber kimdir?',
      'secenekler': ['Hz. İbrahim', 'Hz. Musa', 'Hz. İsa', 'Hz. Nuh'],
      'dogru': 1,
    },
  ];

  int _soruIndex = 0;
  int _puan = 0;
  bool _yariYariyaKullanildi = false;
  bool _pasKullanildi = false;
  List _gizlenenSecenekler = [];

  void _cevapla(int secilen) {
    final dogru = _sorular[_soruIndex]['dogru'] as int;
    if (secilen == dogru) {
      _puan += 10;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Doğru Cevap! +10 Puan'), backgroundColor: Color(0xFF0E6045)),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Yanlış Cevap'), backgroundColor: Colors.redAccent),
      );
    }

    setState(() {
      _gizlenenSecenekler = [];
      if (_soruIndex + 1 < _sorular.length) {
        _soruIndex++;
      } else {
        _soruIndex = 0;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final aktifSoru = _sorular[_soruIndex];
    final secenekler = aktifSoru['secenekler'] as List;

    return Scaffold(
      appBar: AppBar(
        title: const Text('İslami Bilgi Yarışması'),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text('Puan: $_puan',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFD9A74A), fontSize: 16)),
            ),
          )
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _yariYariyaKullanildi
                        ? null
                        : () {
                            final dogru = aktifSoru['dogru'] as int;
                            final yanlislar = [0, 1, 2, 3]..remove(dogru);
                            yanlislar.shuffle();
                            setState(() {
                              _yariYariyaKullanildi = true;
                              _gizlenenSecenekler = [yanlislar[0], yanlislar[1]];
                            });
                          },
                    icon: const Icon(Icons.filter_2),
                    label: const Text('%50 Joker'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _pasKullanildi
                        ? null
                        : () {
                            setState(() {
                              _pasKullanildi = true;
                              _gizlenenSecenekler = [];
                              _soruIndex = (_soruIndex + 1) % _sorular.length;
                            });
                          },
                    icon: const Icon(Icons.skip_next),
                    label: const Text('Pas Jokeri'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF0E6045),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'Soru ${_soruIndex + 1}/${_sorular.length}:\n\n${aktifSoru['soru']}',
                style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 20),
            ...List.generate(secenekler.length, (i) {
              if (_gizlenenSecenekler.contains(i)) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => _cevapla(i),
                  child: Text(secenekler[i], style: const TextStyle(fontSize: 16)),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
class DualarEkrani extends StatelessWidget {
  const DualarEkrani({super.key});

  final List _dualar = const [
    {
      'baslik': 'Sübhaneke Duası',
      'arapca': 'سُبْحَانَكَ اللَّهُمَّ وَبِحَمْدِكَ وَتَبَارَكَ اسْمُكَ وَتَعَالَى جَدُّكَ وَلَا إِلَهَ غَيْرُكَ',
      'okunus': 'Sübhânekellâhümme ve bi hamdik ve tebârakesmük ve teâlâ ceddük ve lâ ilâhe ğayrük.',
      'anlam': 'Allah\'ım! Sen eksik sıfatlardan pak ve uzaksın. Seni daima böyle tenzih eder ve överim.',
    },
    {
      'baslik': 'Rabbena Atina Duası',
      'arapca': 'رَبَّنَا آتِنَا فِي الدُّنْيَا حَسَنَةً وَفِي الْآخِرَةِ حَسَنَةً وَقِنَا عَذَابَ النَّارِ',
      'okunus': 'Rabbenâ âtinâ fiddünyâ haseneten ve fil âhireti haseneten ve kınâ azâbennâr.',
      'anlam': 'Ey Rabbimiz! Bize dünyada da iyilik ver, ahirette de iyilik ver ve bizi cehennem azabından koru.',
    },
    {
      'baslik': 'Ayetel Kürsi',
      'arapca': 'اللَّهُ لَا إِلَٰهَ إِلَّا هُوَ الْحَيُّ الْقَيُّومُ ۚ لَا تَأْخُذُهُ سِنَةٌ وَلَا نَوْمٌ',
      'okunus': 'Allâhü lâ ilâhe illâ hüvel hayyül kayyûm, lâ te’huzühû sinetün ve lâ nevm...',
      'anlam': 'Allah, kendisinden başka hiçbir ilah olmayandır. Diridir, kayyumdur.',
    },
    {
      'baslik': 'Hz. Yunus\'un Sıkıntı Duası',
      'arapca': 'لَّا إِلَٰهَ إِلَّا أَنتَ سُبْحَانَكَ إِنِّي كُنتُ مِنَ الظَّالِمِينَ',
      'okunus': 'Lâ ilâhe illâ ente sübhâneke innî küntü minez zâlimîn.',
      'anlam': 'Senden başka hiçbir ilah yoktur. Seni eksikliklerden uzak tutarım. Gerçekten ben nefsine zulmedenlerden oldum.',
    },
    {
      'baslik': 'Hz. Musa\'nın İnşirah ve Kolaylık Duası',
      'arapca': 'رَبِّ اشْرَحْ لِي صَدْرِي وَيَسِّرْ لِي أَمْرِي وَاحْلُلْ عُقْدَةً مِّن لِّسَانِي يَفْقَهُوا قَوْلِي',
      'okunus': 'Rabbişrah lî sadrî ve yessir lî emrî vahlül ukdeten min lisânî yefkahû kavlî.',
      'anlam': 'Rabbim! Göğsüme genişlik ver, işimi bana kolaylaştır, dilimdeki düğümü çöz ki sözümü iyi anlasınlar.',
    },
    {
      'baslik': 'Rızık ve Bereket Duası',
      'arapca': 'اللَّهُمَّ اكْفِنِي بِحَلَالِكَ عَنْ حَرَامِكَ وَأَغْنِنِي بِفَضْلِكَ عَمَّنْ سِوَاكَ',
      'okunus': 'Allâhümmekfinî bi helâlike an harâmike ve ağninî bi fadlike ammen sivâk.',
      'anlam': 'Allah\'ım! Helal kıldıklarınla yetinip haramlardan uzak durmamı sağla ve lütfunla beni senden başkasına muhtaç etme.',
    },
    {
      'baslik': 'Seyyidül İstiğfar (En Üstün Tövbe Duası)',
      'arapca': 'اللَّهُمَّ أَنْتَ رَبِّي لَا إِلَهَ إِلَّا أَنْتَ خَلَقْتَنِي وَأَنَا عَبْدُكَ',
      'okunus': 'Allâhümme ente Rabbî lâ ilâhe illâ ente halaktenî ve ene abdüke...',
      'anlam': 'Allah\'ım! Sen benim Rabbimsin, senden başka ilah yoktur. Beni sen yarattın ve ben senin kulunum.',
    },
    {
      'baslik': 'Nazar Duası (Kalem 51-52)',
      'arapca': 'وَإِن يَكَادُ الَّذِينَ كَفَرُوا لَيُزْلِقُونَكَ بِأَبْصَارِهِمْ لَمَّا سَمِعُوا الذِّكْرَ',
      'okunus': 'Ve in yekâdüllezîne keferû le yüzlikûneke bi ebsârihim lemmâ semiuz zikra...',
      'anlam': 'O inkâr edenler Zikr\'i işittikleri zaman, neredeyse seni gözleriyle devirivereceklerdi.',
    },
    {
      'baslik': 'Yemek Duası',
      'arapca': 'الْحَمْدُ لِلَّهِ الَّذِي أَطْعَمَنَا وَسَقَانَا وَجَعَلَنَا مُسْلِمِينَ',
      'okunus': 'Elhamdülillâhillezî et’amenâ ve sekânâ ve cealenâ müslimîn.',
      'anlam': 'Bizi yediren, içiren ve Müslüman kılan Allah\'a hamdolsun.',
    },
    {
      'baslik': 'Salavat-ı Şerife',
      'arapca': 'اللَّهُمَّ صَلِّ عَلَى سَيِّدِنَا مُحَمَّدٍ وَعَلَى آلِ سَيِّدِنَا مُحَمَّدٍ',
      'okunus': 'Allâhümme salli alâ seyyidinâ Muhammedin ve alâ âli seyyidinâ Muhammed.',
      'anlam': 'Allah\'ım! Efendimiz Muhammed\'e ve ailesine salat ve selam eyle.',
    },
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dualar & Zikirler (10 Dua)')),
      body: ListView.builder(
        padding: const EdgeInsets.all(14),
        itemCount: _dualar.length,
        itemBuilder: (context, i) {
          final dua = _dualar[i];
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(dua['baslik'],
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFFD9A74A))),
                  const SizedBox(height: 10),
                  Text(dua['arapca'],
                      textAlign: TextAlign.right, style: const TextStyle(fontSize: 22, height: 1.7)),
                  const SizedBox(height: 8),
                  Text('Okunuşu: ${dua['okunus']}',
                      style: const TextStyle(fontStyle: FontStyle.italic, color: Color(0xFF4ADE80))),
                  const SizedBox(height: 6),
                  Text('Anlamı: ${dua['anlam']}'),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
