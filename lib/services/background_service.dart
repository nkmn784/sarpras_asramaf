import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../database/database_helper.dart';
import '../firebase_options.dart';
import 'notification_service.dart';
import 'sync_service.dart';

const String taskPeriodicSync = 'sarpras_periodic_sync_task';
const String taskOneOffSync = 'sarpras_oneoff_sync_task';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );

      // 1. Sinkronisasi otomatis database lokal SQLite <-> Cloud Firestore
      await SyncService.syncSemuaData();

      // 2. Cek laporan kerusakan/usulan baru berstatus 'Menunggu' untuk Pengurus
      final prefs = await SharedPreferences.getInstance();
      final role = prefs.getString('role_aktif') ?? '';
      if (role == 'admin') {
        final semuaLaporan = await DatabaseHelper.instance.getAllLaporanWarga();
        final menunggu = semuaLaporan
            .where((e) => (e['status'] ?? 'Menunggu') == 'Menunggu')
            .toList();

        final jumlahLama =
            prefs.getInt('jumlah_laporan_menunggu_terakhir') ?? 0;
        if (menunggu.length > jumlahLama && menunggu.isNotEmpty) {
          final terbaru = menunggu.first;
          await NotificationService.tampilkanNotifikasiInstan(
            id: 3001,
            judul: 'Laporan Baru Sarpras (${menunggu.length} Menunggu)',
            isi:
                '${terbaru['nama_barang']} di ${terbaru['nama_lokasi']} oleh ${terbaru['nama_pelapor']}.',
          );
        }
        await prefs.setInt('jumlah_laporan_menunggu_terakhir', menunggu.length);
      }

      return true;
    } catch (_) {
      return false;
    }
  });
}

class BackgroundService {
  static Future<void> inisialisasi() async {
    if (kIsWeb) return;

    await Workmanager().initialize(callbackDispatcher);

    await Workmanager().registerPeriodicTask(
      'sarpras_asramaf_periodic_worker',
      taskPeriodicSync,
      frequency: const Duration(minutes: 15),
      constraints: Constraints(networkType: NetworkType.connected),
    );
  }

  static Future<void> jalankanTugasSekaliSekarang() async {
    if (kIsWeb) return;
    await Workmanager().registerOneOffTask(
      'sarpras_oneoff_${DateTime.now().millisecondsSinceEpoch}',
      taskOneOffSync,
    );
  }
}
