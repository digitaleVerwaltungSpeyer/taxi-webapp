// home_page.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<dynamic> coupons = [];
  String qrData = '';
  int? selectedCouponIndex;

  @override
  void initState() {
    super.initState();
    fetchCoupons();
  }

  Future<void> fetchCoupons() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
    setState(() {
      coupons = doc.data()?['coupons'] ?? [];
    });
  }

  Future<void> deactivateCoupon(int index) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    setState(() {
      coupons[index]['value'] = false;
      qrData = '';
      selectedCouponIndex = null;
    });

    await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
      'coupons': coupons,
    });
  }

  void selectCoupon(int index) {
    if (coupons[index]['value'] == true) {
      setState(() {
        selectedCouponIndex = index;
        qrData = '${coupons[index]['amount']}-${DateTime.now().millisecondsSinceEpoch}';
      });
    }
  }

  Color getBackgroundColorByAmount(dynamic amount) {
    if (amount == 5) return Colors.lightBlue.shade300;
    if (amount == 10) return Colors.lightGreen.shade400;
    if (amount == 20) return Colors.orangeAccent.shade200;
    if (amount > 20) return Colors.purple.shade300;
    return Colors.grey.shade400;
  }

  Widget buildCouponCard(Map<String, dynamic> coupon, int index) {
    final isActive = coupon['value'] == true;
    final isSelected = selectedCouponIndex == index;

    return Stack(
      alignment: Alignment.topRight,
      children: [
        InkWell(
          onTap: isActive ? () => selectCoupon(index) : null,
          borderRadius: BorderRadius.circular(16),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            decoration: BoxDecoration(
              color: isActive
                  ? getBackgroundColorByAmount(coupon['amount'])
                  : Colors.grey.shade300,
              borderRadius: BorderRadius.circular(16),
              boxShadow: isSelected
                  ? [const BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 3))]
                  : [],
            ),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Center(
              child: Text(
                coupon['label'] ?? '',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: isActive ? Colors.white : Colors.black54,
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(6.0),
          child: CircleAvatar(
            radius: 10,
            backgroundColor: isActive ? Colors.green : Colors.red,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedCoupon =
    (selectedCouponIndex != null) ? coupons[selectedCouponIndex!] : null;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Image.asset(
              'assets/images/speyer_logo.png',
              height: 32,
            ),
            const SizedBox(width: 10),
            const Text('Meine Gutscheine'),
          ],
        ),
        backgroundColor: Theme.of(context).colorScheme.primary,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Abmelden',
            onPressed: () async {
              await FirebaseAuth.instance.signOut();
            },
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Expanded(
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.2,
                ),
                itemCount: coupons.length,
                itemBuilder: (context, index) {
                  final coupon = coupons[index];
                  return buildCouponCard(coupon, index);
                },
              ),
            ),
            if (qrData.isNotEmpty && selectedCoupon != null) ...[
              const SizedBox(height: 24),
              Text(
                'Gutschein ausgewählt: ${selectedCoupon['label']}',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
              ),
              const SizedBox(height: 12),
              QrImageView(
                data: qrData,
                version: QrVersions.auto,
                size: 220.0,
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: () => deactivateCoupon(selectedCouponIndex!),
                    icon: const Icon(Icons.check),
                    label: const Text('Einlösen'),
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: () {
                      setState(() {
                        selectedCouponIndex = null;
                        qrData = '';
                      });
                    },
                    icon: const Icon(Icons.close),
                    label: const Text('Abbrechen'),
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ]
          ],
        ),
      ),
    );
  }
}
