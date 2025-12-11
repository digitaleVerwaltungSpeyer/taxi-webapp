import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:qr_flutter/qr_flutter.dart';

class PassengerHome extends StatefulWidget {
  const PassengerHome({super.key});

  @override
  State<PassengerHome> createState() => _PassengerHomeState();
}

class _PassengerHomeState extends State<PassengerHome> {
  Map<String, dynamic>? userData;
  bool isLoading = true;
  String? error;

  final amountController = TextEditingController();

  String? lastRequestId; // Letzte Zahlungsanfrage-ID
  double? pendingAmount; // Ausstehender Betrag, den der Nutzer eingegeben hat

  @override
  void initState() {
    super.initState();
    fetchUserData();
  }

  Future<void> fetchUserData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() {
        error = 'Kein Benutzer angemeldet.';
        isLoading = false;
      });
      return;
    }

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      if (!snapshot.exists) {
        setState(() {
          error = 'Benutzerdaten nicht gefunden.';
          isLoading = false;
        });
        return;
      }

      setState(() {
        userData = snapshot.data();
        isLoading = false;
      });
    } catch (e) {
      setState(() {
        error = 'Fehler beim Laden der Daten: $e';
        isLoading = false;
      });
    }
  }

  void onRequestPaymentPressed() {
    setState(() {
      error = null;
    });

    final balance = userData?['balance'] ?? 0;
    final input = amountController.text.trim();

    if (input.isEmpty) {
      setState(() => error = 'Bitte einen Betrag eingeben');
      return;
    }

    final enteredAmount = double.tryParse(input);
    if (enteredAmount == null || enteredAmount <= 0) {
      setState(() => error = 'Ungültiger Betrag');
      return;
    }

    if (enteredAmount > balance) {
      setState(() => error = 'Nicht genügend Guthaben');
      return;
    }

    setState(() {
      pendingAmount = enteredAmount;
    });
  }

  Future<void> sendPaymentRequest() async {
    if (pendingAmount == null) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null || userData == null) return;

    try {
      final docRef = await FirebaseFirestore.instance
          .collection('payment_requests')
          .add({
        'passengerUid': user.uid,
        'passengerEmail': userData!['email'] ?? 'Unbekannt',
        'amount': pendingAmount,
        'status': 'pending',
        'timestamp': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      setState(() {
        lastRequestId = docRef.id;
        amountController.clear();
        pendingAmount = null;
        error = null;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Anfrage wurde gesendet.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = 'Fehler beim Senden: $e';
        pendingAmount = null;
      });
    }
  }

  void cancelPaymentRequest() {
    setState(() {
      pendingAmount = null;
      error = null;
    });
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



  @override
  Widget build(BuildContext context) {
    final currentEmail = userData?['email'] ?? '';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Fahrgast-Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.vpn_key),
            tooltip: 'Passwort ändern',
            onPressed: changePasswordDialog,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Abmelden',
            onPressed: () async {
              await FirebaseAuth.instance.signOut();
              if (!mounted) return;
            },
          ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : error != null
          ? Center(
        child: Text(
          error!,
          style: const TextStyle(color: Colors.red, fontSize: 16),
        ),
      )
          : userData == null
          ? const Center(child: Text('Keine Daten verfügbar.'))
          : Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Kontostand: €${userData!['balance'] ?? 0}',
              style: const TextStyle(
                  fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            const Text('Zahlungsbetrag eingeben:'),
            TextField(
              controller: amountController,
              keyboardType: const TextInputType.numberWithOptions(
                  decimal: true),
              decoration: const InputDecoration(
                hintText: 'z.B. 5',
              ),
            ),
            const SizedBox(height: 10),
            ElevatedButton(
              onPressed: onRequestPaymentPressed,
              child: const Text('Anfrage senden'),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(error!,
                    style: const TextStyle(color: Colors.red)),
              ),
            const SizedBox(height: 20),

            // Zahlungsbestätigung/Abbruch-Karte mit QR-Code und Betrag
            if (pendingAmount != null || lastRequestId != null)
              Card(
                elevation: 4,
                margin: const EdgeInsets.symmetric(vertical: 10),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (pendingAmount != null) ...[
                        Text(
                          'Möchten Sie die Zahlung von €${pendingAmount!.toStringAsFixed(2)} bestätigen?',
                          style: const TextStyle(fontSize: 18),
                        ),
                        const SizedBox(height: 10),
                        // QR-Code mit dem Betrag als Daten, damit Fahrer den Betrag sehen kann
                        QrImageView(
                          data:
                          'Zahlung: €${pendingAmount!.toStringAsFixed(2)}',
                          version: QrVersions.auto,
                          size: 180,
                        ),
                        const SizedBox(height: 15),
                        Row(
                          mainAxisAlignment:
                          MainAxisAlignment.spaceEvenly,
                          children: [
                            ElevatedButton(
                              onPressed: sendPaymentRequest,
                              child: const Text('Bestätigen'),
                            ),
                            ElevatedButton(
                              onPressed: cancelPaymentRequest,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.grey,
                              ),
                              child: const Text('Abbrechen'),
                            ),
                          ],
                        ),
                      ] else if (lastRequestId != null) ...[
                        const Text(
                          'QR-Code für den Fahrer:',
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 10),
                        QrImageView(
                          data: lastRequestId!,
                          version: QrVersions.auto,
                          size: 200.0,
                        ),
                      ],
                    ],
                  ),
                ),
              ),

            const SizedBox(height: 20),
            const Text(
              'Ihre Transaktionen:',
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('transactions')
                    .where('passenger', isEqualTo: currentEmail)
                    .snapshots(),
                builder: (context, passengerSnap) {
                  if (passengerSnap.connectionState ==
                      ConnectionState.waiting) {
                    return const Center(
                        child: CircularProgressIndicator());
                  }

                  final allDocs = passengerSnap.data?.docs ?? [];

                  if (allDocs.isEmpty) {
                    return const Text('Keine Transaktionen gefunden.');
                  }

                  allDocs.sort((a, b) {
                    final tsA = (a['timestamp'] as Timestamp?)
                        ?.toDate() ??
                        DateTime(1970);
                    final tsB = (b['timestamp'] as Timestamp?)
                        ?.toDate() ??
                        DateTime(1970);
                    return tsB.compareTo(tsA);
                  });

                  return ListView(
                    children: allDocs.map((doc) {
                      final data =
                      doc.data() as Map<String, dynamic>;
                      return ListTile(
                        leading: const Icon(Icons.payment),
                        title: Text('Betrag: ${data['amount']} €'),
                        subtitle: Text(
                          'Fahrer: ${data['driver']}\nPassagier: ${data['passenger']}\nDatum: ${data['timestamp'] != null ? (data['timestamp'] as Timestamp).toDate().toString() : '—'}',
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            )
          ],
        ),
      ),
    );
  }
}
