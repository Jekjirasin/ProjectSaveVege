import 'package:flutter/material.dart';
import 'requestpage.dart';
import 'certificatepage.dart';
import 'shopeditpage.dart';



class Shoppage extends StatefulWidget {
  const Shoppage({super.key});

  @override
  State<Shoppage> createState() => _ShoppageState();
}

class _ShoppageState extends State<Shoppage> {
  @override
  Widget build(BuildContext context) {
    final lightBg = const Color(0xFFE7F5E7); // เขียวอ่อนสำหรับพื้นหลังการ์ด
    return Scaffold(
      appBar: AppBar(
        title: const Text("ข้อมูลร้านค้าของฉัน", style: TextStyle(fontSize: 24)),
        backgroundColor: const Color.fromARGB(255, 129, 236, 132),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            // การ์ดข้อมูลร้าน
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: lightBg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  const Text(
                    "ร้าน A",
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    "บ้านเลขที่ 123 หมู่ 1 ตำบล ริมกก\nอำเภอเมือง จังหวัดเชียงราย",
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, height: 1.3),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    "096-1234565",
                    style: TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const Shopeditpage()),
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        side: const BorderSide(color: Colors.grey),
                        backgroundColor: Colors.white,
                      ),
                      child: const Text(
                        "แก้ไขข้อมูล",
                        style: TextStyle(color: Colors.black),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // ปุ่มส่งคำขอตรวจ
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const Requestpage()),
                  );
                },
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  backgroundColor: const Color(0xFF47A7F5), // น้ำเงินอ่อนคล้ายภาพ
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text("ส่งคำขอตรวจ",
                    style: TextStyle(fontSize: 16, color: Colors.white)),
              ),
            ),
            const SizedBox(height: 12),

            // กล่องสถานะทั้งหมด
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: lightBg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  // กล่องบน: รายการที่ "รอตรวจ"
                  _StatusGroup(
                    title: "คะน้ำ",
                    statusText: "รอตรวจ",
                    statusColor: const Color(0xFFFFD54F), // เหลือง
                  ),
                  const SizedBox(height: 8),
                  _StatusGroup(
                    title: "ผักบุ้ง",
                    statusText: "รอตรวจ",
                    statusColor: const Color(0xFFFFD54F), // เหลือง
                  ),
                  const SizedBox(height: 10),

                  // วันที่นัดตรวจ
                  Row(
                    children: [
                      const Expanded(
                        child: Text("วันนัดตรวจ",
                            style: TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 16)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border:
                              Border.all(color: Colors.grey.shade300, width: 1),
                        ),
                        child: const Text("00/00/0000"),
                      )
                    ],
                  ),

                  const SizedBox(height: 16),
                  // กล่องล่าง: รายการที่ "ผ่าน"
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border:
                          Border.all(color: Colors.grey.shade300, width: 1.2),
                    ),
                    child: Column(
                      children: [
                        _StatusRow(
                          label: "แตงกวา",
                          badgeText: "ผ่าน",
                          badgeColor: const Color(0xFF4CAF50), // เขียว
                        ),
                        const SizedBox(height: 8),
                        _StatusRow(
                          label: "มะเขือเทศ",
                          badgeText: "ผ่าน",
                          badgeColor: const Color(0xFF4CAF50), // เขียว
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const Certificate()),
                              );
                            },
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              side: const BorderSide(color: Colors.grey, width: 1.2),
                              backgroundColor: Colors.white,
                            ),
                            child: const Text("ดาวน์โหลดใบรับรอง",
                                style: TextStyle(color: Colors.black)),
                          ),
                        ),

                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
      backgroundColor: const Color(0xFFF5F5F5),
    );
  }
}

/// แถวสถานะแบบง่าย: "ชื่อ" | [ป้ายสถานะ]
class _StatusRow extends StatelessWidget {
  final String label;
  final String badgeText;
  final Color badgeColor;
  const _StatusRow({
    required this.label,
    required this.badgeText,
    required this.badgeColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(label,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: badgeColor,
            borderRadius: BorderRadius.circular(8),
            boxShadow: const [
              BoxShadow(color: Colors.black12, blurRadius: 2)
            ],
          ),
          child: Text(
            badgeText,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

/// กล่องสถานะสไตล์ "ชื่อ" กับป้ายเหลือง "รอตรวจ"
class _StatusGroup extends StatelessWidget {
  final String title;
  final String statusText;
  final Color statusColor;

  const _StatusGroup({
    required this.title,
    required this.statusText,
    required this.statusColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade300, width: 1.2),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(title,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: statusColor,
              borderRadius: BorderRadius.circular(8),
              boxShadow: const [
                BoxShadow(color: Colors.black12, blurRadius: 2)
              ],
            ),
            child: Text(statusText,
                style: const TextStyle(
                    color: Colors.black, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}
