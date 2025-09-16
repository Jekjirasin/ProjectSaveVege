import 'package:flutter/material.dart';

class Shopeditpage extends StatefulWidget {
  const Shopeditpage({super.key});

  @override
  State<Shopeditpage> createState() => _ShopeditpageState();
}

class _ShopeditpageState extends State<Shopeditpage> {
  final _formKey = GlobalKey<FormState>();

  // Controllers
  final _nameCtrl = TextEditingController();
  final _mooCtrl = TextEditingController();
  final _streetCtrl = TextEditingController();
  final _subdistrictCtrl = TextEditingController();
  final _districtCtrl = TextEditingController();
  final _provinceCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _oldPwCtrl = TextEditingController();
  final _newPwCtrl = TextEditingController();

  bool _obscureOldPw = true;
  bool _obscureNewPw = true;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _mooCtrl.dispose();
    _streetCtrl.dispose();
    _subdistrictCtrl.dispose();
    _districtCtrl.dispose();
    _provinceCtrl.dispose();
    _phoneCtrl.dispose();
    _oldPwCtrl.dispose();
    _newPwCtrl.dispose();
    super.dispose();
  }

  void _save() {
    if (_formKey.currentState!.validate()) {
      debugPrint("ชื่อร้าน: ${_nameCtrl.text}");
      debugPrint("หมู่/ที่อยู่: ${_mooCtrl.text}");
      debugPrint("ถนน: ${_streetCtrl.text}");
      debugPrint("ตำบล: ${_subdistrictCtrl.text}");
      debugPrint("อำเภอ: ${_districtCtrl.text}");
      debugPrint("จังหวัด: ${_provinceCtrl.text}");
      debugPrint("เบอร์โทร: ${_phoneCtrl.text}");
      debugPrint("รหัสผ่านเดิม: ${_oldPwCtrl.text}");
      debugPrint("รหัสผ่านใหม่: ${_newPwCtrl.text}");

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("บันทึกข้อมูลเรียบร้อย")),
      );

      // TODO: call API หรือบันทึก DB จริง
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "แก้ไขข้อมูลร้านค้า",
          style: TextStyle(fontSize: 24),
        ),
        backgroundColor: const Color.fromARGB(255, 129, 236, 132),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  TextFormField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: "ชื่อร้าน",
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) =>
                        v == null || v.isEmpty ? "กรุณากรอกชื่อร้าน" : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _mooCtrl,
                    decoration: const InputDecoration(
                      labelText: "ที่อยู่ / หมู่",
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _streetCtrl,
                    decoration: const InputDecoration(
                      labelText: "ถนน",
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _subdistrictCtrl,
                    decoration: const InputDecoration(
                      labelText: "ตำบล",
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _districtCtrl,
                    decoration: const InputDecoration(
                      labelText: "อำเภอ",
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _provinceCtrl,
                    decoration: const InputDecoration(
                      labelText: "จังหวัด",
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: "เบอร์โทรศัพท์",
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) =>
                        v == null || v.isEmpty ? "กรุณากรอกเบอร์โทร" : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _oldPwCtrl,
                    obscureText: _obscureOldPw,
                    decoration: InputDecoration(
                      labelText: "รหัสผ่านเดิม",
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(_obscureOldPw
                            ? Icons.visibility_off
                            : Icons.visibility),
                        onPressed: () {
                          setState(() => _obscureOldPw = !_obscureOldPw);
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _newPwCtrl,
                    obscureText: _obscureNewPw,
                    decoration: InputDecoration(
                      labelText: "รหัสผ่านใหม่",
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(_obscureNewPw
                            ? Icons.visibility_off
                            : Icons.visibility),
                        onPressed: () {
                          setState(() => _obscureNewPw = !_obscureNewPw);
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: const Text(
                        "บันทึกการแก้ไข",
                        style: TextStyle(color: Colors.white, fontSize: 16),
                      ),
                    ),
                  )
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
