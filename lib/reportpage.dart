import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';

class Reportpage extends StatefulWidget {
  const Reportpage({
    super.key,
    required this.shopName,
    this.shopAddress = "บ้านเลขที่ 123 หมู่ 1 ต.ริมกก อ.เมือง จ.เชียงราย",
    this.veggies = const ["คะน้า", "ผักบุ้ง", "แตงกวา"], // รายการผักเริ่มต้น (แก้ได้)
  });

  final String shopName;
  final String shopAddress;
  final List<String> veggies;

  @override
  State<Reportpage> createState() => _ReportpageState();
}

class _ReportpageState extends State<Reportpage> {
  // เก็บสถานะผลตรวจของผักแต่ละรายการ
  late List<_VegResult> _results;

  // เก็บไฟล์ที่อัปโหลด
  String? _pickedFileName;
  PlatformFile? _pickedFile; // ใช้ตอนส่ง API จริง (bytes/path)

  @override
  void initState() {
    super.initState();
    // สร้างรายการผลตรวจเริ่มต้นเป็น "ไม่ผ่าน" ทั้งหมด (หรือจะ default เป็นผ่านก็ได้)
    _results = widget.veggies.map((v) => _VegResult(name: v, isPassed: false)).toList();
  }

  Future<void> _pickFile() async {
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.any, // จำกัดประเภทไฟล์ได้ เช่น FileType.custom + allowedExtensions
      );
      if (res != null && res.files.isNotEmpty) {
        setState(() {
          _pickedFile = res.files.first;
          _pickedFileName = _pickedFile!.name;
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('เลือกไฟล์ไม่สำเร็จ: $e')),
      );
    }
  }

  void _submit() {
    // สร้าง payload ตัวอย่าง
    final payload = {
      "shopName": widget.shopName,
      "shopAddress": widget.shopAddress,
      "results": _results
          .map((r) => {"name": r.name, "passed": r.isPassed})
          .toList(),
      "fileName": _pickedFileName ?? "-",
    };

    // TODO: เรียก API บันทึกผลตรวจจริง
    debugPrint("== บันทึกผลตรวจ ==");
    debugPrint(payload.toString());

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("บันทึกผลตรวจเรียบร้อย")),
    );

    // ปิดหน้าหลังบันทึก (ถ้าต้องการ)
    // Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final sectionBg = const Color(0xFFE7F5E7);

    return Scaffold(
      appBar: AppBar(
        title: const Text("แจ้งผลตรวจ", style: TextStyle(fontSize: 24)),
        backgroundColor: const Color.fromARGB(255, 129, 236, 132),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              // SECTION 1: ข้อมูลร้าน
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: sectionBg,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text("ข้อมูลร้าน",
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    const SizedBox(height: 10),
                    Text("ชื่อร้าน: ${widget.shopName}",
                        style: const TextStyle(fontSize: 16)),
                    const SizedBox(height: 6),
                    Text("ที่อยู่: ${widget.shopAddress}",
                        style: const TextStyle(fontSize: 16)),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // SECTION 2: ผลตรวจผัก (checkbox)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: sectionBg,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text("ผลตรวจผัก",
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    const SizedBox(height: 8),

                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _results.length,
                      separatorBuilder: (_, __) => const Divider(height: 8),
                      itemBuilder: (context, i) {
                        final item = _results[i];
                        return CheckboxListTile(
                          title: Text(item.name,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                          subtitle: Text(item.isPassed ? "ผ่าน" : "ไม่ผ่าน",
                              style: TextStyle(
                                color: item.isPassed ? Colors.green : Colors.red,
                              )),
                          value: item.isPassed,
                          onChanged: (val) => setState(() => item.isPassed = val ?? false),
                          controlAffinity: ListTileControlAffinity.leading,
                          activeColor: Colors.green,
                          contentPadding: EdgeInsets.zero,
                        );
                      },
                    ),
                    const SizedBox(height: 8),

                    // ปุ่มอัปโหลดไฟล์
                    OutlinedButton.icon(
                      onPressed: _pickFile,
                      icon: const Icon(Icons.upload_file),
                      label: const Text("อัปโหลดไฟล์ผลตรวจ"),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: Colors.grey),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                    if (_pickedFileName != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              "ไฟล์ที่เลือก: $_pickedFileName",
                              style: const TextStyle(fontSize: 14),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          TextButton(
                            onPressed: () => setState(() {
                              _pickedFileName = null;
                              _pickedFile = null;
                            }),
                            child: const Text("ลบไฟล์"),
                          )
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // ปุ่มบันทึก
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    "บันทึกผลตรวจ",
                    style: TextStyle(color: Colors.white, fontSize: 16),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
      backgroundColor: const Color(0xFFF5F5F5),
    );
  }
}

// โมเดลภายในหน้า สำหรับเก็บผลตรวจของผักแต่ละรายการ
class _VegResult {
  final String name;
  bool isPassed;
  _VegResult({required this.name, this.isPassed = false});
}
