import 'package:flutter/material.dart';
import 'adminpage.dart';

class Loginadminpage extends StatefulWidget {
  const Loginadminpage({super.key});

  @override
  State<Loginadminpage> createState() => _LoginadminpageState();
}

class _LoginadminpageState extends State<Loginadminpage> {
  final TextEditingController _usernameCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();
  bool _obscurePw = true;

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "เข้าสู่ระบบผู้ดูแล",
          style: TextStyle(fontSize: 24),
        ),
        backgroundColor: const Color.fromARGB(255, 129, 236, 132),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 32),

            // ช่อง Username
            TextField(
              controller: _usernameCtrl,
              decoration: const InputDecoration(
                labelText: "Admin Username",
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.admin_panel_settings),
              ),
            ),
            const SizedBox(height: 16),

            // ช่อง Password
            TextField(
              controller: _passwordCtrl,
              obscureText: _obscurePw,
              decoration: InputDecoration(
                labelText: "Password",
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.lock),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePw ? Icons.visibility_off : Icons.visibility,
                  ),
                  onPressed: () {
                    setState(() {
                      _obscurePw = !_obscurePw;
                    });
                  },
                ),
              ),
            ),
            const SizedBox(height: 24),

            // ปุ่มเข้าสู่ระบบผู้ดูแล
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: () {
                debugPrint("Admin เข้าสู่ระบบ: ${_usernameCtrl.text}");

                // ✅ ไปหน้า Adminpage
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const Adminpage()),
                );
              },
              child: const Text(
                "เข้าสู่ระบบผู้ดูแล",
                style: TextStyle(fontSize: 18, color: Colors.white),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
