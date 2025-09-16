import 'package:flutter/material.dart';

class Firstpage extends StatelessWidget {
  const Firstpage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "SafeVege firstpage.dart",
          style: TextStyle(fontSize: 24),
        ),
        backgroundColor: const Color.fromARGB(255, 129, 236, 132),
      ),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text("This is the first page"),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () {
                // 🔗 ไปหน้า showlocation ด้วย named route
                Navigator.pushNamed(context, '/showlocation');
              },
              child: const Text("เริ่มต้นการใช้งาน"),
            ),
          ],
        ),
      ),
    );
  }
}
