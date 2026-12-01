import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BluetoothPrinterService {
  BluetoothPrinterService._();
  static final BluetoothPrinterService instance = BluetoothPrinterService._();

  static const _prefPrinterMac = 'jarfi_bt_printer_mac';
  static const _prefPrinterName = 'jarfi_bt_printer_name';

  String? connectedMac;
  String? connectedName;

  Future<bool> requestPermissions() async {
    final statuses = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();
    return statuses.values.any((s) => s.isGranted || s.isLimited);
  }

  Future<List<BluetoothInfo>> getPairedPrinters() async {
    await requestPermissions();
    final enabled = await PrintBluetoothThermal.bluetoothEnabled;
    if (!enabled) {
      throw Exception('Bluetooth HP tidak aktif. Silakan aktifkan Bluetooth terlebih dahulu.');
    }
    return PrintBluetoothThermal.pairedBluetooths;
  }

  Future<bool> isConnected() async {
    try {
      return await PrintBluetoothThermal.connectionStatus;
    } catch (_) {
      return false;
    }
  }

  Future<bool> connect(String macAddress, String name) async {
    await requestPermissions();
    final ok = await PrintBluetoothThermal.connect(macPrinterAddress: macAddress);
    if (ok) {
      connectedMac = macAddress;
      connectedName = name;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefPrinterMac, macAddress);
      await prefs.setString(_prefPrinterName, name);
    }
    return ok;
  }

  Future<bool> reconnectSaved() async {
    final prefs = await SharedPreferences.getInstance();
    final mac = prefs.getString(_prefPrinterMac);
    final name = prefs.getString(_prefPrinterName) ?? 'Thermal Printer';
    if (mac == null || mac.isEmpty) return false;
    return connect(mac, name);
  }

  Future<void> disconnect() async {
    await PrintBluetoothThermal.disconnect;
    connectedMac = null;
    connectedName = null;
  }

  Future<bool> printWifiReceipt({
    required String wifiName,
    required String address,
    required String phone,
    required String paymentInfo,
    required String invoiceNo,
    required String customerName,
    required String pppoeUsername,
    required String packageName,
    required String billingMonth,
    required num amount,
    required num cashPaid,
    required String paymentMethod,
    required String cashierName,
  }) async {
    var connected = await isConnected();
    if (!connected) {
      connected = await reconnectSaved();
    }
    if (!connected) {
      throw Exception('Printer Bluetooth belum terhubung. Pilih printer terlebih dahulu.');
    }

    final profile = await CapabilityProfile.load();
    final generator = Generator(PaperSize.mm58, profile);
    final List<int> bytes = [];

    final idr = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    final nowStr = DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now());
    final change = (cashPaid - amount).clamp(0, double.infinity);

    bytes.addAll(generator.reset());
    bytes.addAll(generator.text(
      wifiName.toUpperCase(),
      styles: const PosStyles(align: PosAlign.center, bold: true, height: PosTextSize.size2),
    ));
    if (address.isNotEmpty) {
      bytes.addAll(generator.text(address, styles: const PosStyles(align: PosAlign.center)));
    }
    if (phone.isNotEmpty) {
      bytes.addAll(generator.text('WA/Telp: $phone', styles: const PosStyles(align: PosAlign.center)));
    }
    bytes.addAll(generator.hr());
    bytes.addAll(generator.text(
      'STRUK PEMBAYARAN WIFI',
      styles: const PosStyles(align: PosAlign.center, bold: true),
    ));
    bytes.addAll(generator.hr());

    bytes.addAll(generator.row([
      PosColumn(text: 'No. Inv', width: 4),
      PosColumn(text: '#$invoiceNo', width: 8, styles: const PosStyles(align: PosAlign.right)),
    ]));
    bytes.addAll(generator.row([
      PosColumn(text: 'Tanggal', width: 4),
      PosColumn(text: nowStr, width: 8, styles: const PosStyles(align: PosAlign.right)),
    ]));
    bytes.addAll(generator.row([
      PosColumn(text: 'Kasir', width: 4),
      PosColumn(text: cashierName, width: 8, styles: const PosStyles(align: PosAlign.right)),
    ]));
    bytes.addAll(generator.hr(ch: '-'));

    bytes.addAll(generator.row([
      PosColumn(text: 'Nama', width: 4),
      PosColumn(text: customerName, width: 8, styles: const PosStyles(align: PosAlign.right, bold: true)),
    ]));
    bytes.addAll(generator.row([
      PosColumn(text: 'PPPoE', width: 4),
      PosColumn(text: pppoeUsername, width: 8, styles: const PosStyles(align: PosAlign.right)),
    ]));
    bytes.addAll(generator.row([
      PosColumn(text: 'Paket', width: 4),
      PosColumn(text: packageName, width: 8, styles: const PosStyles(align: PosAlign.right)),
    ]));
    bytes.addAll(generator.row([
      PosColumn(text: 'Periode', width: 4),
      PosColumn(text: billingMonth, width: 8, styles: const PosStyles(align: PosAlign.right)),
    ]));
    bytes.addAll(generator.row([
      PosColumn(text: 'Metode', width: 4),
      PosColumn(text: paymentMethod, width: 8, styles: const PosStyles(align: PosAlign.right)),
    ]));
    bytes.addAll(generator.hr(ch: '-'));

    bytes.addAll(generator.row([
      PosColumn(text: 'TAGIHAN', width: 5, styles: const PosStyles(bold: true)),
      PosColumn(text: idr.format(amount), width: 7, styles: const PosStyles(align: PosAlign.right, bold: true)),
    ]));
    bytes.addAll(generator.row([
      PosColumn(text: 'BAYAR', width: 5),
      PosColumn(text: idr.format(cashPaid), width: 7, styles: const PosStyles(align: PosAlign.right)),
    ]));
    bytes.addAll(generator.row([
      PosColumn(text: 'KEMBALI', width: 5),
      PosColumn(text: idr.format(change), width: 7, styles: const PosStyles(align: PosAlign.right)),
    ]));

    bytes.addAll(generator.hr());
    bytes.addAll(generator.text(
      'STATUS: LUNAS',
      styles: const PosStyles(align: PosAlign.center, bold: true),
    ));
    if (paymentInfo.isNotEmpty) {
      bytes.addAll(generator.text(paymentInfo, styles: const PosStyles(align: PosAlign.center)));
    }
    bytes.addAll(generator.text(
      'Terima kasih atas pembayaran Anda!',
      styles: const PosStyles(align: PosAlign.center),
    ));
    bytes.addAll(generator.text(
      'JARFI NOC - Abadi Jaya',
      styles: const PosStyles(align: PosAlign.center),
    ));
    bytes.addAll(generator.feed(3));

    return PrintBluetoothThermal.writeBytes(bytes);
  }
}
