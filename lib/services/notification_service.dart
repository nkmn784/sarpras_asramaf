import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import 'preference_service.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _sudahInit = false;

  static const int idAlarmInspeksiHarian = 1001;

  static const AndroidNotificationDetails _androidDetail =
      AndroidNotificationDetails(
        'sarpras_asramaf_channel',
        'Notifikasi Sarpras Asrama F',
        channelDescription:
            'Pengingat inspeksi rutin, jatuh tempo peminjaman, & laporan warga',
        importance: Importance.max,
        priority: Priority.high,
      );

  static const NotificationDetails _notifDetails = NotificationDetails(
    android: _androidDetail,
  );

  static Future<void> inisialisasi() async {
    if (kIsWeb || _sudahInit) return;

    tz.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation('Asia/Jakarta'));
    } catch (_) {}

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);

    await _plugin.initialize(settings: initSettings);

    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlugin?.requestNotificationsPermission();

    _sudahInit = true;

    // Sinkronkan jadwal alarm inspeksi harian sesuai preferensi tersimpan
    final aktifInspeksi = await PreferenceService.getPengingatInspeksi();
    if (aktifInspeksi) {
      final jam = await PreferenceService.getJamInspeksi();
      await jadwalkanAlarmInspeksiHarian(jam);
    }
  }

  static Future<void> tampilkanNotifikasiInstan({
    required int id,
    required String judul,
    required String isi,
  }) async {
    if (kIsWeb) return;
    if (!_sudahInit) await inisialisasi();
    await _plugin.show(
      id: id,
      title: judul,
      body: isi,
      notificationDetails: _notifDetails,
    );
  }

  static Future<void> jadwalkanAlarmInspeksiHarian(String jamMenit) async {
    if (kIsWeb) return;
    if (!_sudahInit) await inisialisasi();

    final parts = jamMenit.split(':');
    final jam = int.tryParse(parts.first) ?? 8;
    final menit = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;

    final sekarang = tz.TZDateTime.now(tz.local);
    var jadwal = tz.TZDateTime(
      tz.local,
      sekarang.year,
      sekarang.month,
      sekarang.day,
      jam,
      menit,
    );

    if (jadwal.isBefore(sekarang)) {
      jadwal = jadwal.add(const Duration(days: 1));
    }

    await _plugin.zonedSchedule(
      id: idAlarmInspeksiHarian,
      title: 'Jadwal Inspeksi Sarpras Asrama F',
      body: 'Waktunya pengecekan rutin kondisi fasilitas & inventaris ruangan.',
      scheduledDate: jadwal,
      notificationDetails: _notifDetails,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  static Future<void> batalkanAlarmInspeksi() async {
    if (kIsWeb) return;
    await _plugin.cancel(id: idAlarmInspeksiHarian);
  }

  static int _buatIdPinjam(String idPinjam) {
    return (idPinjam.hashCode.abs() % 100000) + 2000;
  }

  static Future<void> jadwalkanPengingatPeminjaman({
    required String idPinjam,
    required String namaSantri,
    required String namaBarang,
    required String batasKembaliStr,
  }) async {
    if (kIsWeb) return;
    if (!_sudahInit) await inisialisasi();

    final dt = DateTime.tryParse(batasKembaliStr.replaceAll(' ', 'T'));
    if (dt == null) return;

    final jadwal = tz.TZDateTime.from(dt, tz.local);
    if (jadwal.isBefore(tz.TZDateTime.now(tz.local))) return;

    await _plugin.zonedSchedule(
      id: _buatIdPinjam(idPinjam),
      title: 'Tenggat Pengembalian Alat Sarpras',
      body:
          '$namaBarang yang dipinjam $namaSantri memasuki batas waktu kembali ($batasKembaliStr).',
      scheduledDate: jadwal,
      notificationDetails: _notifDetails,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  static Future<void> batalkanPengingatPeminjaman(String idPinjam) async {
    if (kIsWeb) return;
    await _plugin.cancel(id: _buatIdPinjam(idPinjam));
  }
}
