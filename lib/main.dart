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
class SureListesiEkrani extends StatelessWidget {
  const SureListesiEkrani({super.key});

  Future _sureleriGetir() async {
    final res = await http.get(Uri.parse('https://api.alquran.cloud/v1/surah'));
    return json.decode(res.body)['data'];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Kur\'an-ı Kerim (Sesli & Mealli)')),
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
                subtitle: Text('${sure['numberOfAyahs']} Ayet • Sesli Dinle & Takip Et'),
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
  final ScrollController _scrollController = ScrollController();
  List _arapca = [];
  List _okunus = [];
  List _meal = [];
  bool _yukleniyor = true;
  int _calinanAyetIndex = -1;
  bool _oynatiliyor = false;

  @override
  void initState() {
    super.initState();
    _ayetleriYukle();
    _player.onPlayerComplete.listen((_) {
      if (_oynatiliyor && _calinanAyetIndex + 1 < _arapca.length) {
        _ayetiOynat(_calinanAyetIndex + 1);
      } else {
        if (mounted) setState(() => _oynatiliyor = false);
      }
    });
  }

  @override
  void dispose() {
    _player.stop();
    _player.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _ayetleriYukle() async {
    final url =
        'https://api.alquran.cloud/v1/surah/${widget.sureNo}/editions/ar.alafasy,tr.transliteration,tr.diyanet';
    final res = await http.get(Uri.parse(url));
    final data = json.decode(res.body)['data'];
    if (mounted) {
      setState(() {
        _arapca = data[0]['ayahs'];
        _okunus = data[1]['ayahs'];
        _meal = data[2]['ayahs'];
        _yukleniyor = false;
      });
    }
  }

  Future<void> _ayetiOynat(int index) async {
    final sesUrl = _arapca[index]['audio'];
    setState(() {
      _calinanAyetIndex = index;
      _oynatiliyor = true;
    });
    await _player.play(UrlSource(sesUrl));
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        index * 170.0,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    }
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
                  setState(() => _oynatiliyor = false);
                } else {
                  _ayetiOynat(_calinanAyetIndex == -1 ? 0 : _calinanAyetIndex);
                }
              },
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: _yukleniyor
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(14),
              itemCount: _arapca.length,
              itemBuilder: (context, i) {
                final aktif = i == _calinanAyetIndex;
                return GestureDetector(
                  onTap: () => _ayetiOynat(i),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: aktif
                          ? const Color(0xFF0E6045).withOpacity(0.25)
                          : Theme.of(context).cardColor,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: aktif ? const Color(0xFFD9A74A) : Colors.grey.withOpacity(0.2),
                        width: aktif ? 2 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            CircleAvatar(
                              radius: 14,
                              backgroundColor: aktif ? const Color(0xFFD9A74A) : const Color(0xFF0E6045),
                              child: Text('${_arapca[i]['numberInSurah']}',
                                  style: const TextStyle(fontSize: 12, color: Colors.white)),
                            ),
                            Icon(
                              aktif && _oynatiliyor ? Icons.volume_up : Icons.play_circle_outline,
                              color: aktif ? const Color(0xFFD9A74A) : Colors.grey,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _arapca[i]['text'],
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontSize: 24, height: 1.8),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Okunuşu: ${_okunus[i]['text']}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontStyle: FontStyle.italic,
                            color: Color(0xFF4ADE80),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Anlamı: ${_meal[i]['text']}',
                          style: const TextStyle(fontSize: 15),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class DualarEkrani extends StatelessWidget {
  const DualarEkrani({super.key});

  final List> _dualar = const [
    {
      'baslik': 'Sübhaneke Duası',
      'arapca': 'سُبْحَانَكَ اللَّهُمَّ وَبِحَمْدِكَ وَتَبَارَكَ اسْمُكَ وَتَعَالَى جَدُّكَ وَلَا إِلَهَ غَيْرُكَ',
      'okunus': 'Sübhânekellâhümme ve bi hamdik ve tebârakesmük ve teâlâ ceddük ve lâ ilâhe ğayrük.',
      'anlam': 'Allah\'ım! Sen eksik sıfatlardan pak ve uzaksın. Seni daima böyle tenzih eder ve överim. Senin adın mübarektir. Varlığın her şeyden üstündür. Senden başka ilah yoktur.',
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
      'anlam': 'Allah, kendisinden başka hiçbir ilah olmayandır. Diridir, kayyumdur. O\'nu ne bir uyuklama tutabilir, ne de bir uyku...',
    },
    {
      'baslik': 'Yemek Duası',
      'arapca': 'الْحَمْدُ لِلَّهِ الَّذِي أَطْعَمَنَا وَسَقَانَا وَجَعَلَنَا مُسْلِمِينَ',
      'okunus': 'Elhamdülillâhillezî et’amenâ ve sekânâ ve cealenâ müslimîn.',
      'anlam': 'Bizi yediren, içiren ve Müslüman kılan Allah\'a hamdolsun.',
    },
    {
      'baslik': 'Nazar Duası (Kalem 51-52)',
      'arapca': 'وَإِن يَكَادُ الَّذِينَ كَفَرُوا لَيُزْلِقُونَكَ بِأَبْصَارِهِمْ لَمَّا سَمِعُوا الذِّكْرَ',
      'okunus': 'Ve in yekâdüllezîne keferû le yüzlikûneke bi ebsârihim lemmâ semiuz zikra ve yekûlûne innehû le mecnûn. Ve mâ hüve illâ zikrun lil âlemîn.',
      'anlam': 'O inkâr edenler Zikr\'i (Kur\'an\'ı) işittikleri zaman, neredeyse seni gözleriyle devirivereceklerdi. Hâlâ da "Hiç şüphe yok o bir delidir" derler. Oysa o (Kur\'an), âlemler için ancak bir öğüttür.',
    },
    {
      'baslik': 'Salavat-ı Şerife',
      'arapca': 'اللَّهُمَّ صَلِّ عَلَى سَيِّدِنَا مُحَمَّدٍ وَعَلَى آلِ سَيِّدِنَا مُحَمَّدٍ',
      'okunus': 'Allâhümme salli alâ seyyidinâ Muhammedin ve alâ âli seyyidinâ Muhammed.',
      'anlam': 'Allah\'ım! Efendimiz Muhammed\'e ve Efendimiz Muhammed\'in ailesine salat ve selam eyle.',
    },
  ];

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
}
