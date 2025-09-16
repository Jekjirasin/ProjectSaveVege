import 'package:flutter/material.dart';
import 'appointmentpage.dart';
import 'reportpage.dart';

class Adminpage extends StatefulWidget {
  const Adminpage({super.key});

  @override
  State<Adminpage> createState() => _AdminpageState();
}

class _AdminpageState extends State<Adminpage> {
  // ตัวอย่างคำขอจากร้านค้า
  final List<String> _requests = const [
    "สวนผักปลอดสาร A",
    "Green Veggie Market",
    "Organic Corner",
    "บ้านสวนผักไร้สารพิษ",
    "Fresh Farm Chiangrai",
  ];

  void _schedule(String shop) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Appointmentpage(
          shopName: shop,
          shopAddress: "ที่อยู่ของ $shop",
          lat: 19.9,
          lng: 99.8,
        ),
      ),
    );
  }

  void _report(String shop) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Reportpage(
          shopName: shop,
          shopAddress: "ที่อยู่ของ $shop",
          veggies: ["คะน้า", "ผักบุ้ง", "แตงกวา"], // 📌 ส่งผักตัวอย่างไป
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cardBg = const Color(0xFFF6FFF4);

    return Scaffold(
      appBar: AppBar(
        title: const Text("คำขอตรวจสอบ", style: TextStyle(fontSize: 24)),
        backgroundColor: const Color.fromARGB(255, 129, 236, 132),
        centerTitle: true,
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: _requests.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          final shop = _requests[i];
          return Container(
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.green.shade100),
              boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 2)],
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(shop,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _schedule(shop),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          icon: const Icon(Icons.event, color: Colors.white),
                          label: const Text("นัดวันตรวจ",
                              style: TextStyle(color: Colors.white)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _report(shop),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            side: const BorderSide(color: Colors.green, width: 1.2),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          icon: const Icon(Icons.assignment_turned_in,
                              color: Colors.green),
                          label: const Text("แจ้งผล",
                              style: TextStyle(color: Colors.green)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
      backgroundColor: const Color(0xFFF5F5F5),
    );
  }
}
