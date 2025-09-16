import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // สำหรับ Clipboard
import 'package:geolocator/geolocator.dart';
// import 'package:geocoding/geocoding.dart';

class Requestpage extends StatefulWidget {
  const Requestpage({super.key});

  @override
  State<Requestpage> createState() => _RequestpageState();
}

class _RequestpageState extends State<Requestpage> {
  final _formKey = GlobalKey<FormState>();

  // สมมุติว่าดึงมาจากฐานข้อมูล
  final String shopName = "ร้าน A";
  final String shopAddress =
      "บ้านเลขที่ 123 หมู่ 1 ตำบล ริมกก อำเภอเมือง จังหวัดเชียงราย";

  // รายชื่อผัก (เริ่ม 2 ช่อง)
  final List<TextEditingController> _veggieCtrls = [
    TextEditingController(),
    TextEditingController(),
  ];

  // เก็บพิกัดล่าสุด
  double? _lat;
  double? _lng;

  @override
  void dispose() {
    for (final c in _veggieCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _attachCurrentLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('กรุณาเปิด Location Service')));
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('ไม่ได้รับสิทธิ์ตำแหน่ง')));
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.best,
      );
      _lat = pos.latitude;
      _lng = pos.longitude;

      final coord = '$_lat,$_lng';
      await Clipboard.setData(ClipboardData(text: coord));

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('แนบตำแหน่งแล้ว และคัดลอกพิกัด: $coord')),
      );

      setState(() {});
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('เกิดข้อผิดพลาด: $e')));
    }
  }

  void _addVeggieField() {
    setState(() {
      _veggieCtrls.add(TextEditingController());
    });
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    final veggies =
        _veggieCtrls.map((c) => c.text.trim()).where((t) => t.isNotEmpty).toList();

    debugPrint("== ส่งคำขอ ==");
    debugPrint("ร้าน: $shopName");
    debugPrint("ที่อยู่: $shopAddress");
    debugPrint("ผักที่ตรวจ: $veggies");
    debugPrint("พิกัด: ${_lat ?? "-"}, ${_lng ?? "-"}");

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('ส่งคำขอเรียบร้อย')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lightBg = const Color(0xFFE7F5E7);

    return Scaffold(
      appBar: AppBar(
        title: const Text("ส่งคำขอตรวจ", style: TextStyle(fontSize: 24)),
        backgroundColor: const Color.fromARGB(255, 129, 236, 132),
        centerTitle: true,
      ),
      body: Form(
        key: _formKey,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // การ์ดข้อมูลร้าน (โชว์เฉย ๆ ไม่ให้กรอกเอง)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: lightBg,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("ชื่อร้าน: $shopName",
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Text("ที่อยู่: $shopAddress",
                          style: const TextStyle(fontSize: 16)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // รายชื่อผักที่ต้องการตรวจ
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: lightBg,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text("รายชื่อผักที่ต้องการตรวจ",
                                style: TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w700)),
                          ),
                          TextButton.icon(
                            onPressed: _addVeggieField,
                            icon: const Icon(Icons.add),
                            label: const Text("เพิ่มรายการ"),
                          )
                        ],
                      ),
                      const SizedBox(height: 8),
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _veggieCtrls.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, i) {
                          return Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: _veggieCtrls[i],
                                  decoration: InputDecoration(
                                    labelText: "ชื่อผัก #${i + 1}",
                                    border: const OutlineInputBorder(),
                                  ),
                                  validator: (v) {
                                    // บังคับให้มีอย่างน้อย 1 ช่องที่ไม่ว่าง
                                    if (i == 0) {
                                      final anyFilled = _veggieCtrls.any((c) => c.text.trim().isNotEmpty);
                                      return anyFilled ? null : "กรอกอย่างน้อย 1 รายการ";
                                    }
                                    return null;
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (_veggieCtrls.length > 1)
                                IconButton(
                                  tooltip: "ลบช่องนี้",
                                  onPressed: () {
                                    setState(() {
                                      _veggieCtrls.removeAt(i).dispose();
                                    });
                                  },
                                  icon: const Icon(Icons.delete_outline),
                                ),
                            ],
                          );
                        },

                      ),
                      const SizedBox(height: 16),

                      // ✅ ย้ายปุ่มแนบตำแหน่งมาไว้ใต้รายชื่อผัก
                      OutlinedButton.icon(
                        onPressed: _attachCurrentLocation,
                        icon: const Icon(Icons.my_location),
                        label: const Text("แนบตำแหน่งร้านค้า"),
                      ),
                      if (_lat != null && _lng != null) ...[
                        const SizedBox(height: 8),
                        SelectableText("พิกัด: $_lat, $_lng",
                            style: const TextStyle(color: Colors.black54)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 80),
              ],
            ),
          ),
        ),
      ),

      // ปุ่มส่งคำขอ
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          color: Colors.white,
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF47A7F5),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape:
                    RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text("ส่งคำขอ",
                  style: TextStyle(color: Colors.white, fontSize: 16)),
            ),
          ),
        ),
      ),
    );
  }
}
