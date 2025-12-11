import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class FahrerHome extends StatefulWidget {
  const FahrerHome({super.key});

  @override
  State<FahrerHome> createState() => _FahrerHomeState();
}

class _FahrerHomeState extends State<FahrerHome> {
  final TextEditingController idController = TextEditingController();
  DocumentSnapshot? paymentRequestDoc;
  String? error;
  bool isLoading = false;
  Map<String, dynamic>? userData;

  @override
  void initState() {
    super.initState();
    fetchUserData();
  }

  Future<void> fetchUserData() async {
    setState(() {
      isLoading = true;
    });
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() {
        error = 'Kein Benutzer angemeldet.';
        isLoading = false;
      });
      return;
    }
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      if (!doc.exists) {
        setState(() {
          error = 'Benutzerdaten nicht gefunden.';
          isLoading = false;
        });
        return;
      }
      setState(() {
        userData = doc.data();
        isLoading = false;
      });
    } catch (e) {
      setState(() {
        error = 'Fehler beim Laden der Daten: $e';
        isLoading = false;
      });
    }
  }

  Future<void> fetchPaymentRequestById() async {
    final id = idController.text.trim();
    if (id.isEmpty) {
      setState(() {
        error = 'Bitte eine Request-ID eingeben.';
        paymentRequestDoc = null;
      });
      return;
    }
    setState(() {
      isLoading = true;
      error = null;
      paymentRequestDoc = null;
    });
    try {
      final doc = await FirebaseFirestore.instance
          .collection('payment_requests')
          .doc(id)
          .get();
      if (!doc.exists) {
        setState(() {
          error = 'Keine Anfrage mit dieser ID gefunden.';
          paymentRequestDoc = null;
          isLoading = false;
        });
        return;
      }
      setState(() {
        paymentRequestDoc = doc;
        isLoading = false;
      });
    } catch (e) {
      setState(() {
        error = 'Fehler beim Laden der Anfrage: $e';
        isLoading = false;
        paymentRequestDoc = null;
      });
    }
  }

  Future<void> approveRequest() async {
    if (paymentRequestDoc == null || userData == null) return;
    final requestData = paymentRequestDoc!.data() as Map<String, dynamic>;
    final passengerUid = requestData['passengerUid'];
    final passengerEmail = requestData['passengerEmail'];
    final amount = requestData['amount'];
    final status = requestData['status'];

    if (status != 'pending') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Die Anfrage ist nicht mehr offen.')),
      );
      return;
    }

    final driver = FirebaseAuth.instance.currentUser;
    if (driver == null) return;

    try {
      final passengerRef =
      FirebaseFirestore.instance.collection('users').doc(passengerUid);
      final driverRef =
      FirebaseFirestore.instance.collection('users').doc(driver.uid);

      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final passengerSnap = await transaction.get(passengerRef);
        final driverSnap = await transaction.get(driverRef);

        final passengerBalance = (passengerSnap['balance'] ?? 0) as num;
        final driverBalance = (driverSnap['balance'] ?? 0) as num;

        if (passengerBalance < amount) {
          throw Exception('Nicht genügend Guthaben beim Passagier.');
        }

        transaction.update(
            passengerRef, {'balance': passengerBalance - amount});
        transaction.update(driverRef, {'balance': driverBalance + amount});
        transaction.update(
            paymentRequestDoc!.reference, {'status': 'confirmed'});

        transaction.set(
          FirebaseFirestore.instance.collection('transactions').doc(),
          {
            'passenger': passengerEmail,
            'driver': userData!['email'] ?? 'Fahrer',
            'amount': amount,
            'timestamp': FieldValue.serverTimestamp(),
            'paymentRequestId': paymentRequestDoc!.id,
          },
        );
      });

      setState(() {
        paymentRequestDoc = null;
        idController.clear();
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Transaktion bestätigt.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Fehler: $e')),
      );
    }
  }

  Future<void> cancelRequest() async {
    if (paymentRequestDoc == null) return;
    try {
      await paymentRequestDoc!.reference.update({'status': 'cancelled'});
      setState(() {
        paymentRequestDoc = null;
        idController.clear();
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Anfrage wurde storniert.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Fehler: $e')),
      );
    }
  }
  Future<void> changePasswordDialog() async {
    final oldPassController = TextEditingController();
    final newPassController = TextEditingController();
    final confirmPassController = TextEditingController();
    String? dialogError;

    //
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        //
        return StatefulBuilder(builder: (context, setStateDialog) {
          return AlertDialog(
            title: const Text('Passwort ändern'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (dialogError != null)
                  Text(dialogError!, style: const TextStyle(color: Colors.red)),
                TextField(
                  controller: oldPassController,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Altes Passwort'),
                ),
                TextField(
                  controller: newPassController,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Neues Passwort'),
                ),
                TextField(
                  controller: confirmPassController,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Neues Passwort bestätigen'),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false), //
                child: const Text('Abbrechen'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final oldPass = oldPassController.text.trim();
                  final newPass = newPassController.text.trim();
                  final confirmPass = confirmPassController.text.trim();

                  if (oldPass.isEmpty || newPass.isEmpty || confirmPass.isEmpty) {
                    setStateDialog(() {
                      dialogError = 'Bitte alle Felder ausfüllen';
                    });
                    return;
                  }

                  if (newPass != confirmPass) {
                    setStateDialog(() {
                      dialogError = 'Neue Passwörter stimmen nicht überein';
                    });
                    return;
                  }

                  final user = FirebaseAuth.instance.currentUser;
                  if (user == null || user.email == null) {
                    setStateDialog(() {
                      dialogError = 'Benutzer nicht gefunden';
                    });
                    return;
                  }

                  try {
                    final credential = EmailAuthProvider.credential(
                      email: user.email!,
                      password: oldPass,
                    );

                    await user.reauthenticateWithCredential(credential);

                    if (!mounted) return;

                    await user.updatePassword(newPass);

                    if (!mounted) return;

                    //
                    Navigator.of(dialogContext).pop(true);
                  } catch (e) {
                    setStateDialog(() {
                      dialogError = 'Fehler: $e';
                    });
                  }
                },
                child: const Text('Ändern'),
              ),
            ],
          );
        });
      },
    );

    //
    if (result == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Passwort erfolgreich geändert')),
      );
    }
  }


  void openQRScanner() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => QRScanPage(
          onScanned: (id) {
            idController.text = id;
            fetchPaymentRequestById();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentEmail = userData?['email'] ?? '';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Fahrer-Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.vpn_key),
            tooltip: 'Passwort ändern',
            onPressed: changePasswordDialog,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await FirebaseAuth.instance.signOut();
            },
          )
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (userData != null)
              Text(
                  'Willkommen , ${userData!['email'] ?? 'Fahrer'}',
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.bold)),
            if (userData != null)
              Text('Kontostand: €${userData!['balance'] ?? 0}',
                  style: const TextStyle(fontSize: 18)),
            const SizedBox(height: 24),
            const Text('Payment Request ID eingeben oder scannen:',
                style: TextStyle(fontSize: 16)),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: idController,
                    decoration: const InputDecoration(
                      labelText: 'Payment Request ID',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: fetchPaymentRequestById,
                  child: const Text('Prüfen'),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.qr_code_scanner, size: 32),
                  onPressed: openQRScanner,
                ),
              ],
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(error!,
                    style: const TextStyle(color: Colors.red)),
              ),
            const SizedBox(height: 20),
            const Text(
              'Ihre Transaktionen:',
              style:
              TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('transactions')
                    .where('passenger', isEqualTo: currentEmail)
                    .snapshots(),
                builder: (context, passengerSnap) {
                  return StreamBuilder<QuerySnapshot>(
                    stream: FirebaseFirestore.instance
                        .collection('transactions')
                        .where('driver', isEqualTo: currentEmail)
                        .snapshots(),
                    builder: (context, driverSnap) {
                      if (passengerSnap.connectionState ==
                          ConnectionState.waiting ||
                          driverSnap.connectionState ==
                              ConnectionState.waiting) {
                        return const Center(
                            child: CircularProgressIndicator());
                      }

                      final allDocs = [
                        ...?passengerSnap.data?.docs,
                        ...?driverSnap.data?.docs
                      ];

                      allDocs.sort((a, b) {
                        final tsA =
                            (a['timestamp'] as Timestamp?)?.toDate() ??
                                DateTime(1970);
                        final tsB =
                            (b['timestamp'] as Timestamp?)?.toDate() ??
                                DateTime(1970);
                        return tsB.compareTo(tsA);
                      });

                      if (allDocs.isEmpty) {
                        return const Text(
                            'Keine Transaktionen gefunden.');
                      }

                      return ListView(
                        children: allDocs.map((doc) {
                          final data =
                          doc.data() as Map<String, dynamic>;
                          return ListTile(
                            leading: const Icon(Icons.payment),
                            title:
                            Text('Betrag: ${data['amount']} €'),
                            subtitle: Text(
                              'Fahrer: ${data['driver']}\nPassagier: ${data['passenger']}\nDatum: ${data['timestamp'] != null ? (data['timestamp'] as Timestamp).toDate().toString() : '—'}',
                            ),
                          );
                        }).toList(),
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
            if (paymentRequestDoc != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Builder(builder: (context) {
                    final data = paymentRequestDoc!.data()
                    as Map<String, dynamic>;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            'Passagier: ${data['passengerEmail'] ?? ''}',
                            style: const TextStyle(fontSize: 16)),
                        Text('Betrag: €${data['amount']}',
                            style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold)),
                        Text('Status: ${data['status']}',
                            style: const TextStyle(fontSize: 16)),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            ElevatedButton(
                              onPressed: data['status'] == 'pending'
                                  ? approveRequest
                                  : null,
                              child: const Text('Bestätigen'),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.red),
                              onPressed: data['status'] == 'pending'
                                  ? cancelRequest
                                  : null,
                              child: const Text('Stornieren'),
                            ),
                          ],
                        ),
                      ],
                    );
                  }),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class QRScanPage extends StatelessWidget {
  final Function(String) onScanned;
  const QRScanPage({super.key, required this.onScanned});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('QR-Code scannen')),
      body: MobileScanner(
        onDetect: (capture) {
          final List<Barcode> barcodes = capture.barcodes;
          if (barcodes.isNotEmpty) {
            final String? code = barcodes.first.rawValue;
            if (code != null && code.isNotEmpty) {
              onScanned(code);
              Navigator.pop(context);
            }
          }
        },
      ),
    );
  }
}
