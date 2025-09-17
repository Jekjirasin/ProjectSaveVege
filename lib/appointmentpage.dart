import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart'; // ✅ ใช้เปิด Google Maps

class Appointmentpage extends StatefulWidget {
  const Appointmentpage({
    super.key,
    this.shopName = "ร้าน A",
    this.shopAddress = "บ้านเลขที่ 123 หมู่ 1 ต.ริมกก อ.เมือง จ.เชียงราย",
    this.lat,
    this.lng,
    this.veggies = const ["คะน้า", "ผักบุ้ง"], // ✅ รายชื่อผักที่ส่งตรวจ (ค่าเริ่มต้น)
  });

  // ข้อมูลร้าน/คำขอ
  final String shopName;
  final String shopAddress;
  final double? lat;
  final double? lng;
  final List<String> veggies;

  @override
  State<Appointmentpage> createState() => _AppointmentpageState();
}

class _AppointmentpageState extends State<Appointmentpage> {
  DateTime? _selectedDate;
  final _noteCtrl = TextEditingController();

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  // ✅ เปิด Google Maps เพื่อนำทางไปยังพิกัดที่ได้รับมา
  Future<void> _openGoogleMaps(double lat, double lng) async {
    final url = Uri.parse("https://www.google.com/maps/dir/?api=1&destination=$lat,$lng");
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } else {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("ไม่สามารถเปิด Google Maps ได้")),
      );
    }
  }

  void _submit() {
    if (_selectedDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("กรุณาเลือกวันตรวจ")),
      );
      return;
    }

    final dateStr =
        "${_selectedDate!.day.toString().padLeft(2, '0')}/"
        "${_selectedDate!.month.toString().padLeft(2, '0')}/"
        "${_selectedDate!.year}";

    // TODO: เรียก API/บันทึก DB จริง
    debugPrint("== นัดวันตรวจ ==");
    debugPrint("ร้าน: ${widget.shopName}");
    debugPrint("ที่อยู่: ${widget.shopAddress}");
    debugPrint("ผักที่ส่งตรวจ: ${widget.veggies.join(", ")}");
    debugPrint("พิกัด: ${widget.lat ?? '-'}, ${widget.lng ?? '-'}");
    debugPrint("วันตรวจ: $dateStr");
    debugPrint("หมายเหตุ: ${_noteCtrl.text}");

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("กำหนดวันตรวจ: $dateStr เรียบร้อย")),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lightBg = const Color(0xFFE7F5E7);
    final primary = const Color(0xFF47A7F5); // โทนหลักของปุ่ม/ไฮไลต์

    return Scaffold(
      appBar: AppBar(
        title: const Text("นัดวันตรวจ", style: TextStyle(fontSize: 24)),
        backgroundColor: const Color.fromARGB(255, 129, 236, 132),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              // SECTION 1: ข้อมูลร้าน + พิกัด + รายชื่อผัก
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: lightBg,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      "ข้อมูลร้านที่ส่งคำขอ",
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                    const SizedBox(height: 10),
                    Text("ชื่อร้าน: ${widget.shopName}",
                        style: const TextStyle(fontSize: 16)),
                    const SizedBox(height: 6),
                    Text("ที่อยู่: ${widget.shopAddress}",
                        style: const TextStyle(fontSize: 16)),
                    const SizedBox(height: 6),

                    // ✅ ปุ่มเปิดแผนที่นำทางใน Google Maps (ถ้ามีพิกัด)
                    if (widget.lat != null && widget.lng != null)
                      TextButton.icon(
                        onPressed: () => _openGoogleMaps(widget.lat!, widget.lng!),
                        icon: const Icon(Icons.map, color: Colors.blue),
                        label: Text(
                          "เปิดแผนที่นำทาง (${widget.lat}, ${widget.lng})",
                          style: const TextStyle(color: Colors.blue),
                        ),
                      )
                    else
                      const Text(
                        "พิกัดแนบ: -",
                        style: TextStyle(fontSize: 16, color: Colors.black87),
                      ),

                    const SizedBox(height: 10),
                    const Text(
                      "ผักที่ส่งตรวจ:",
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    ...widget.veggies.map(
                      (v) => Text("• $v", style: const TextStyle(fontSize: 16)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // SECTION 2: ปฏิทิน + หมายเหตุ + ปุ่มกำหนดวัน (สบายตาขึ้น)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: lightBg,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      "เลือกวันตรวจ",
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      "เลือกวันตั้งแต่วันนี้ไปจนถึงภายใน 1 ปี",
                      style: TextStyle(color: Colors.black54, fontSize: 13),
                    ),
                    const SizedBox(height: 10),

                    // 👉 การ์ดสำหรับปฏิทิน — อ่านง่าย นุ่มตา
                    Card(
                      elevation: 1.5,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                        child: Theme(
                          // ปรับโทนสีของปฏิทินให้ชัดขึ้น อ่านง่าย
                          data: Theme.of(context).copyWith(
                            colorScheme: Theme.of(context).colorScheme.copyWith(
                                  primary: primary,          // สีเลือกวัน / ปุ่มเปลี่ยนเดือน
                                  onPrimary: Colors.white,   // สีตัวอักษรบนพื้น primary
                                  surface: Colors.white,     // พื้นหลังปฏิทิน
                                  onSurface: Colors.black87, // สีตัวหนังสือปฏิทิน
                                ),
                            textTheme: Theme.of(context).textTheme.copyWith(
                                  titleMedium: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                            // สำหรับ Flutter เวอร์ชันใหม่ ๆ จะมี DatePickerTheme ใช้ร่วมได้
                            datePickerTheme: const DatePickerThemeData(
                              backgroundColor: Colors.white,
                              dayOverlayColor: MaterialStatePropertyAll(Color(0x1447A7F5)),
                              todayForegroundColor: MaterialStatePropertyAll(Colors.black87),
                              todayBorder: BorderSide(color: Color(0xFF47A7F5)),
                            ),
                          ),
                          child: CalendarDatePicker(
                            initialDate: DateTime.now(),
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(const Duration(days: 365)),
                            onDateChanged: (d) => setState(() => _selectedDate = d),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),
                    TextField(
                      controller: _noteCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: "รายละเอียดเพิ่มเติม (ถ้ามี)",
                        border: OutlineInputBorder(),
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 16),

                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primary,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Text(
                          "กำหนดวันตรวจ",
                          style: TextStyle(color: Colors.white, fontSize: 16),
                        ),
                      ),
                    ),
                  ],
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
