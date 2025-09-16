import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'shoppage.dart';
import 'loginadminpage.dart';
import 'registerpage.dart';

// เรียก API
import 'package:safevege/repositories/auth_repository.dart';

class Loginuserpage extends StatefulWidget {
  const Loginuserpage({super.key});

  @override
  State<Loginuserpage> createState() => _LoginuserpageState();
}

class _LoginuserpageState extends State<Loginuserpage> {
  final TextEditingController _usernameCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();

  final _authRepo = AuthRepository();

  bool _obscurePw = true;
  bool _loading = false;
  String? _error;

  bool get _canSubmit =>
      _usernameCtrl.text.trim().isNotEmpty &&
      _passwordCtrl.text.trim().isNotEmpty;

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _doLogin() async {
    if (!_canSubmit) {
      setState(() => _error = "กรอก Username และ Password ให้ครบ");
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // ✅ login คืนค่าเป็น Map<String, dynamic> ตามที่ปรับ repository แล้ว
      final Map<String, dynamic> result = await _authRepo.login(
        _usernameCtrl.text.trim(),
        _passwordCtrl.text.trim(),
      );

      if (!mounted) return;

      final bool success = result['success'] == true;
      final dynamic shopIdRaw = result['shop_id'];

      if (success && shopIdRaw != null) {
        // แปลงให้เป็น int อย่างปลอดภัย
        final int shopId = (shopIdRaw is int)
            ? shopIdRaw
            : int.tryParse(shopIdRaw.toString()) ?? -1;

        if (shopId <= 0) {
          setState(() => _error = "รูปแบบ shop_id ไม่ถูกต้อง");
          return;
        }

        // ✅ เก็บ shop_id ลง SharedPreferences
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt('shop_id', shopId);

        // แสดงผลและนำทางต่อ
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("เข้าสู่ระบบสำเร็จ (shop_id: $shopId)")),
        );

        // ✅ นำทางไป Shoppage โดย 'ไม่ส่งพารามิเตอร์' แล้ว
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const Shoppage()),
        );
      } else {
        setState(() => _error = "เข้าสู่ระบบไม่สำเร็จ");
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = "เกิดข้อผิดพลาด: $e");
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final border = const OutlineInputBorder();

    return Scaffold(
      appBar: AppBar(
        title: const Text("เข้าสู่ระบบ", style: TextStyle(fontSize: 24)),
        backgroundColor: const Color.fromARGB(255, 129, 236, 132),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 32),

            TextField(
              controller: _usernameCtrl,
              decoration: InputDecoration(
                labelText: "Username",
                border: border,
                prefixIcon: const Icon(Icons.person),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),

            TextField(
              controller: _passwordCtrl,
              obscureText: _obscurePw,
              decoration: InputDecoration(
                labelText: "Password",
                border: border,
                prefixIcon: const Icon(Icons.lock),
                suffixIcon: IconButton(
                  icon:
                      Icon(_obscurePw ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _obscurePw = !_obscurePw),
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),

            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              ),

            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: (_loading || !_canSubmit) ? null : _doLogin,
              child: _loading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2),
                    )
                  : const Text("เข้าสู่ระบบ",
                      style: TextStyle(fontSize: 18, color: Colors.white)),
            ),

            const SizedBox(height: 16),

            const Row(
              children: [
                Expanded(child: Divider(thickness: 1)),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8.0),
                  child: Text("หรือ"),
                ),
                Expanded(child: Divider(thickness: 1)),
              ],
            ),
            const SizedBox(height: 16),

            OutlinedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const Registerpage()),
                );
              },
              child: const Text("สมัครสมาชิก", style: TextStyle(fontSize: 18)),
            ),

            const Spacer(),

            OutlinedButton(
              style: OutlinedButton.styleFrom(
                side: const BorderSide(
                    color: Color.fromARGB(255, 63, 141, 63), width: 1.5),
                padding:
                    const EdgeInsets.symmetric(vertical: 14, horizontal: 24),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const Loginadminpage()),
                );
              },
              child: const Text("เข้าสู่ระบบผู้ดูแล",
                  style: TextStyle(fontSize: 16, color: Colors.black)),
            ),
          ],
        ),
      ),
    );
  }
}
