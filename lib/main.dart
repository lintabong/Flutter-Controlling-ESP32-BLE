import 'package:flutter/material.dart';
import 'dart:async';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

final Guid serviceUUID = Guid("12345678-1234-1234-1234-1234567890ab");
final Guid charUUID = Guid("abcdefab-1234-5678-1234-abcdefabcdef");

void main() {
  runApp(const MyApp());
}

BluetoothDevice? connectedDevice;

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'ESP32 BLE Controller',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF2B2B2B),
        primaryColor: Colors.grey.shade800,

        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF1F1F1F),
          foregroundColor: Colors.grey,
          elevation: 2,
        ),

        bottomNavigationBarTheme: const BottomNavigationBarThemeData(
          backgroundColor: Color(0xFF1F1F1F),
          selectedItemColor: Colors.white,
          unselectedItemColor: Colors.grey,
        ),

        textTheme: const TextTheme(
          bodyMedium: TextStyle(color: Colors.white),
        ),

        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.grey.shade800,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
      home: const HomePage(),
    );
  }
}


class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool get isConnected => connectedDevice != null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ESP32 BLE Controller')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            // ===== TOP BUTTON =====
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ScanPage()),
                  );
                  setState(() {});
                },
                child: const Text('Scan Bluetooth'),
              ),
            ),

            const SizedBox(height: 20),

            // ===== BOTTOM BUTTON =====
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: isConnected
                    ? () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const SecondPage(),
                          ),
                        );
                      }
                    : null,
                child: const Text('Go to Second Page'),
              ),
            ),

            const SizedBox(height: 40),

            Text(
              isConnected
                  ? '✅ Connected to ${connectedDevice!.platformName}'
                  : '❌ Not Connected',
              style: const TextStyle(fontSize: 16),
            ),
          ],
        ),
      ),
    );
  }
}

// =================================================
// SCAN PAGE
// =================================================
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final List<ScanResult> results = [];

  @override
  void initState() {
    super.initState();
    startScan();
  }

  Future<void> startScan() async {
  results.clear();

  // 1️⃣ Request permissions
  await [
    Permission.bluetoothScan,
    Permission.bluetoothConnect,
    Permission.location,
  ].request();

  // 2️⃣ Ensure Bluetooth is ON
  await FlutterBluePlus.turnOn();

  // 3️⃣ Start scan
  await FlutterBluePlus.startScan(
    timeout: const Duration(seconds: 5),
  );

  // 4️⃣ Listen results
  FlutterBluePlus.scanResults.listen((r) {
    setState(() {
      results
        ..clear()
        ..addAll(r);
    });
  });
}

  Future<void> connect(BluetoothDevice device) async {
    try {
      await device.connect(timeout: const Duration(seconds: 10));
    } catch (_) {}
    connectedDevice = device;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan Devices'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: startScan,
          ),
        ],
      ),
      body: ListView.builder(
        itemCount: results.length,
        itemBuilder: (context, index) {
          final device = results[index].device;
          final name = device.platformName.isNotEmpty
              ? device.platformName
              : 'Unknown';

          return ListTile(
            title: Text(name),
            subtitle: Text(device.remoteId.toString()),
            trailing: ElevatedButton(
              onPressed: () => connect(device),
              child: const Text('CONNECT'),
            ),
          );
        },
      ),
    );
  }
}

// =================================================
// SECOND PAGE
// =================================================


class SecondPage extends StatefulWidget {
  const SecondPage({super.key});

  @override
  State<SecondPage> createState() => _SecondPageState();
}

class _SecondPageState extends State<SecondPage> {
  BluetoothCharacteristic? targetChar;
  int _currentIndex = 0;
  Timer? send2Timer;

  @override
  void initState() {
    super.initState();
    discoverCharacteristic();
  }

  Future<void> discoverCharacteristic() async {
    if (connectedDevice == null) return;

    final services = await connectedDevice!.discoverServices();
    for (var service in services) {
      if (service.uuid == serviceUUID) {
        for (var c in service.characteristics) {
          if (c.uuid == charUUID) {
            targetChar = c;
            return;
          }
        }
      }
    }
  }

  Future<void> sendCommand(String cmd) async {
    if (targetChar == null) return;

    await targetChar!.write(
      cmd.codeUnits,
      withoutResponse: true,
    );
  }

  // =========================
  // HOLD SEND "2"
  // =========================
  void startSending2() {
    sendCommand("2"); // send immediately
    send2Timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => sendCommand("2"),
    );
  }

  void stopSending2() {
    send2Timer?.cancel();
    send2Timer = null;
  }

  @override
  void dispose() {
    stopSending2();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Controller")),
      body: _currentIndex == 0 ? buttonTab() : voiceTab(),

      // =========================
      // BOTTOM TAB MENU
      // =========================
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (i) => setState(() => _currentIndex = i),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.smart_button),
            label: "Button",
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.mic),
            label: "Voice Command",
          ),
        ],
      ),
    );
  }

  // =========================
  // TAB 1 — BUTTON
  // =========================
  Widget buttonTab() {
    return Container(
      // color: const Color(0xFF2B2B2B),
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // ===== TOP: IGNITION =====
            PressableCircleButton(
              icon: Icons.vpn_key,
              label: "Ignition",
              size: 70,
              onTap: () => sendCommand("1"),
            ),

            const SizedBox(height: 30),

            // ===== MIDDLE ROW =====
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                PressableCircleButton(
                  icon: Icons.arrow_left,
                  label: "Left",
                  size: 70,
                  onTap: () => sendCommand("2"),
                ),

                const SizedBox(width: 20),

                // ===== CENTER ENGINE =====
                PressableCircleButton(
                  icon: Icons.power_settings_new,
                  label: "ENGINE\nSTART / STOP",
                  size: 130,
                  isMain: true,
                  onTap: () => sendCommand("0"),
                ),

                const SizedBox(width: 20),

                PressableCircleButton(
                  icon: Icons.arrow_right,
                  label: "Right",
                  size: 70,
                  onTap: () => sendCommand("3"),
                ),
              ],
            ),

            const SizedBox(height: 30),

            // ===== BOTTOM ROW =====
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                PressableCircleButton(
                  icon: Icons.warning,
                  label: "Hazard",
                  size: 70,
                  onTap: () => sendCommand("4"),
                ),
                const SizedBox(width: 40),
                PressableCircleButton(
                  icon: Icons.volume_up,
                  label: "Horn",
                  size: 70,
                  onTap: () => sendCommand("5"),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }


  // =========================
  // TAB 2 — VOICE (DESIGN ONLY)
  // =========================
  Widget voiceTab() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.blue.withOpacity(0.15),
            ),
            child: IconButton(
              iconSize: 64,
              icon: const Icon(Icons.mic),
              onPressed: () {},
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            "Tap to speak",
            style: TextStyle(fontSize: 18),
          ),
          const SizedBox(height: 30),
          const Divider(),
          const Text("Example commands"),
          const SizedBox(height: 8),
          const Text("• Forward"),
          const Text("• Stop"),
          const Text("• Mode one"),
        ],
      ),
    );
  }
}

class PressableCircleButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final double size;
  final VoidCallback onTap;
  final bool isMain;
  final Color iconColor;

  const PressableCircleButton({
    super.key,
    required this.icon,
    required this.label,
    required this.size,
    required this.onTap,
    this.isMain = false,
    this.iconColor = Colors.grey,
  });

  @override
  State<PressableCircleButton> createState() =>
      _PressableCircleButtonState();
}

class _PressableCircleButtonState extends State<PressableCircleButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        GestureDetector(
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) {
            setState(() => _pressed = false);
            widget.onTap();
          },
          onTapCancel: () => setState(() => _pressed = false),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            transform: Matrix4.translationValues(
              0,
              _pressed ? 4 : 0, // move down
              0,
            ),
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: widget.isMain
                    ? [Colors.grey.shade700, Colors.black]
                    : [Colors.grey.shade600, Colors.grey.shade900],
              ),
              border: Border.all(color: Colors.grey.shade400, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black54,
                  blurRadius: _pressed ? 4 : 10,
                  offset: Offset(0, _pressed ? 2 : 6),
                ),
              ],
            ),
            child: AnimatedScale(
              scale: _pressed ? 0.95 : 1.0,
              duration: const Duration(milliseconds: 120),
              child: Center(
                child: Icon(
                  widget.icon,
                  size: widget.isMain ? 50 : 32,
                  color: widget.iconColor,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          widget.label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.grey.shade300,
            fontSize: widget.isMain ? 12 : 11,
          ),
        ),
      ],
    );
  }
}


// Widget circleButton({
//   required IconData icon,
//   required String label,
//   required double size,
//   required VoidCallback onTap,
//   bool isMain = false,
//   Color iconColor = Colors.white,
// }) {
//   return Column(
//     children: [
//       GestureDetector(
//         onTap: onTap,
//         child: Container(
//           width: size,
//           height: size,
//           decoration: BoxDecoration(
//             shape: BoxShape.circle,
//             gradient: RadialGradient(
//               colors: isMain
//                   ? [Colors.grey.shade800, Colors.black]
//                   : [Colors.grey.shade700, Colors.grey.shade900],
//             ),
//             boxShadow: const [
//               BoxShadow(
//                 color: Colors.black54,
//                 blurRadius: 10,
//                 offset: Offset(0, 4),
//               )
//             ],
//             border: Border.all(color: Colors.grey.shade400, width: 2),
//           ),
//           child: Center(
//             child: Icon(
//               icon,
//               size: isMain ? 50 : 32,
//               color: iconColor,
//             ),
//           ),
//         ),
//       ),
//       const SizedBox(height: 8),
//       Text(
//         label,
//         textAlign: TextAlign.center,
//         style: TextStyle(
//           color: Colors.grey.shade300,
//           fontSize: isMain ? 12 : 11,
//         ),
//       ),
//     ],
//   );
// }
