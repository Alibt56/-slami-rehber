import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import 'package:adhan/adhan.dart';
import 'package:intl/intl.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:audioplayers/audioplayers.dart';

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
          NavigationDestination(icon: Icon(Icons.favorite_border), selectedIcon: Icon(Icons.favorite), label: 'Dualar'),
        ],
      ),
    );
  }
}

// --- 1. EKRAN: GÖRSELDEKİ HUZUR VAKTİ ANA EKRANI ---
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
    _gpsKonumAl();
    _sayacTimer = Timer.periodic(const Duration(seconds: 1), (_) => _geriSayimGuncelle());
  }

  @override
  void dispose() {
    _sayacTimer?.cancel();
    super.dispose();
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
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      }
    }
  }

  String _turkceTarih() {
    final aylar = [
      '', 'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
      'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'
    ];
    final gunler = [
      '', 'Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'
    ];
    final now = DateTime.now();
    return '${now.day} ${aylar[now.month]} ${now.year} ${gunler[now.weekday]}';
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
            // ÜST BAR
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E6045).withOpacity(0.25),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.nightlight_round, color: Color(0xFF4ADE80), size: 22),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Huzur Vakti', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      Text('Günlük İbadet & Kur\'an Rehberi', style: TextStyle(fontSize: 12, color: Colors.grey)),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  onPressed: () {
                    setState(() => _bildirimAktif = !_bildirimAktif);
                    if (_bildirimAktif && _prayerTimes != null) {
                      _bildirimleriKur(_prayerTimes!);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Ezan vakti bildirimleri aktif edildi')),
                      );
                    }
                  },
                  icon: Icon(
                    _bildirimAktif ? Icons.notifications_active : Icons.notifications_off,
                    color: const Color(0xFF4ADE80),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filledTonal(
                  onPressed: widget.onTemaDegistir,
                  icon: Icon(widget.karanlikMod ? Icons.light_mode : Icons.dark_mode),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // ANA YEŞİL VAKİT KARTI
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
                          Text(_sehir, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 16)),
                        ],
                      ),
                      InkWell(
                        onTap: _gpsKonumAl,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.my_location, color: Color(0xFF6EE7B7), size: 14),
                              SizedBox(width: 4),
                              Text('GPS Konum', style: TextStyle(color: Colors.white, fontSize: 12)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Text('Sıradaki Vakit: ', style: TextStyle(color: Colors.white70, fontSize: 15)),
                      Text(_siradakiVakitAdi, style: const TextStyle(color: Color(0xFF4ADE80), fontSize: 16, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _kalanSure,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 40,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                    ),
                  ),
                  Text(_turkceTarih(), style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  const SizedBox(height: 18),

                  // 6'LI VAKİT IZGARASI
                  if (_prayerTimes != null)
                    GridView.count(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisCount: 3,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 1.25,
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
            const SizedBox(height: 16),

            // BUGÜNKÜ NAMAZ TAKİBİ KARTI
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: widget.karanlikMod ? const Color(0xFF1A1E1C) : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.grey.withOpacity(0.2)),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Icon(Icons.check_circle_outline, color: Color(0xFF4ADE80)),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Bugünkü Namaz Takibi', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                            Text('Vakitleri kıldıkça işaretleyin', style: TextStyle(fontSize: 12, color: Colors.grey)),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0E6045).withOpacity(0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text('$kilinanSayisi/5', style: const TextStyle(color: Color(0xFF4ADE80), fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: _namazTakibi.keys.map((vakit) {
                      final kilindi = _namazTakibi[vakit]!;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _namazTakibi[vakit] = !kilindi),
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              color: kilindi
                                  ? const Color(0xFF0E6045)
                                  : (widget.karanlikMod ? const Color(0xFF232825) : const Color(0xFFEBF0ED)),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: kilindi ? const Color(0xFF4ADE80) : Colors.transparent,
                              ),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  kilindi ? Icons.check_circle : Icons.radio_button_unchecked,
                                  size: 16,
                                  color: kilindi ? Colors.white : Colors.grey,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  vakit,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: kilindi ? Colors.white : null,
                                  ),
                                ),
                              ],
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
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: aktif ? const Color(0xFFD9A74A) : Colors.black.withOpacity(0.22),
        borderRadius: BorderRadius.circular(14),
        border: aktif ? Border.all(color: Colors.white70, width: 1.5) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(ad, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500)),
              const Icon(Icons.notifications, color: Color(0xFFFDE047), size: 15),
            ],
          ),
          Text(
            saat,
            style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}

// --- 2. EKRAN: SESLİ TİLAVET VE OTOMATİK TAKİPLİ KUR'AN-I KERİM ---
class SureListesiEkrani extends StatelessWidget {
  const SureListesiEkrani({super.key});

  Future _sureleriGetir() async {
    final res = await http.get(Uri.parse('https://api.alquran.cloud/v1/surah'));
    return json.decode(res.body)['data'];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Günlük Dualar & Sureler')),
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
                  Text(dua['baslik']!,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFFD9A74A))),
                  const SizedBox(height: 10),
                  Text(dua['arapca']!,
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
