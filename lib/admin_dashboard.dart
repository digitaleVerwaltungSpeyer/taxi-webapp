// ignore_for_file: unused_import

import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'login_page.dart';
import 'dart:io';
import 'package:csv/csv.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'csv_web_download_stub.dart'
if (dart.library.html) 'csv_web_download_web.dart'
as web_download;


class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  final TextEditingController emailController = TextEditingController();
  String selectedRole = 'Fahrgast';
  String? tempPassword;
  String message = '';
  bool loading = false;


  String generateTempPassword() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return List.generate(8, (index) => chars[Random().nextInt(chars.length)]).join();
  }

  Future<void> sendEmailJS(String email, String password) async {
    final serviceId = dotenv.env['EMAILJS_SERVICE_ID'];
    final templateId = dotenv.env['EMAILJS_TEMPLATE_ID'];
    final publicKey = dotenv.env['EMAILJS_PUBLIC_KEY'];

    final url = Uri.parse('https://api.emailjs.com/api/v1.0/email/send');

    final response = await http.post(
      url,
      headers: {
        'origin': 'http://localhost',
        'Content-Type': 'application/json',
      },
      body: json.encode({
        'service_id': serviceId,
        'template_id': templateId,
        'user_id': publicKey,
        'template_params': {
          'email': email,
          'password': password,
        },
      }),
    );

    if (response.statusCode != 200) {
      throw Exception('E-Mail konnte nicht gesendet werden');
    }
  }

  Future<void> createUserSimple() async {
    final email = emailController.text.trim();
    final password = generateTempPassword();

    try {
      final userCredential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final uid = userCredential.user!.uid;

      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'email': email,
        'role': selectedRole,
        'balance': selectedRole == 'Fahrgast' ? 400 : 0,
        'transactions': [],
      });

      await sendEmailJS(email, password);

      setState(() {
        message = 'Benutzer erfolgreich erstellt und E-Mail gesendet.';
        emailController.clear();
        tempPassword = password;
      });
    } on FirebaseAuthException catch (e) {
      setState(() {
        message = 'Fehler: ${e.message}';
      });
    }
  }

  Stream<QuerySnapshot> fetchUsersStream() {
    return FirebaseFirestore.instance.collection('users').snapshots();
  }

  void showTransactions(BuildContext context, String email) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Transaktionen von $email'),
          content: SizedBox(
            width: double.maxFinite,
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('transactions')
                  .where('passenger', isEqualTo: email)
                  .snapshots(),
              builder: (context, passengerSnap) {
                return StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('transactions')
                      .where('driver', isEqualTo: email)
                      .snapshots(),
                  builder: (context, driverSnap) {
                    if (passengerSnap.connectionState == ConnectionState.waiting ||
                        driverSnap.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    final allDocs = [
                      ...?passengerSnap.data?.docs,
                      ...?driverSnap.data?.docs
                    ];

                    if (allDocs.isEmpty) {
                      return const Text('Keine Transaktionen gefunden.');
                    }

                    return ListView(
                      children: allDocs.map((doc) {
                        final data = doc.data() as Map<String, dynamic>;
                        return ListTile(
                          leading: const Icon(Icons.payment),
                          title: Text('Betrag: ${data['amount']} €'),
                          subtitle: Text(
                            'Fahrer: ${data['driver']}\nPassagier: ${data['passenger']}\nDatum: ${data['timestamp']}',
                          ),
                        );
                      }).toList(),
                    );
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              child: const Text('Schließen'),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        );
      },
    );
  }

  void showManageUserDialog(BuildContext context, String uid, String email, double currentBalance,String role) {
    final TextEditingController amountController = TextEditingController();

    String dialogMessage = '';
    bool loading = false;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setState) {
            Future<void> addBalance() async {
              final text = amountController.text.trim();
              final amount = double.tryParse(text);
              if (amount == null || amount <= 0) {
                setState(() {
                  dialogMessage = 'Bitte einen gültigen Betrag eingeben.';
                });
                return;
              }
              setState(() {
                dialogMessage = '';
                loading = true;
              });
              try {
                final docRef = FirebaseFirestore.instance.collection('users').doc(uid);
                final snapshot = await docRef.get();
                final oldBalance = (snapshot.data()?['balance'] ?? 0).toDouble();
                await docRef.update({'balance': oldBalance + amount});
                setState(() {
                  dialogMessage = 'Betrag erfolgreich hinzugefügt.';
                  amountController.clear();
                  loading = false;
                });
              } catch (e) {
                setState(() {
                  dialogMessage = 'Fehler beim Hinzufügen des Betrags.';
                  loading = false;
                });
              }
            }

            Future<void> sendNewPassword() async {
              setState(() {
                dialogMessage = '';
                loading = true;
              });


              final newPass = generateTempPassword();
              try {

                await FirebaseFirestore.instance.collection('users').doc(uid).update({
                  'customPassword': newPass,
                });

                await sendEmailJS(email, newPass);
                setState(() {
                  dialogMessage = 'Neues Passwort erfolgreich gesetzt und per E-Mail gesendet.';
                  loading = false;
                });
              } catch (e) {
                setState(() {
                  dialogMessage = 'Fehler beim Setzen des Passworts oder beim Senden der E-Mail.';
                  loading = false;
                });
              }
            }


            return AlertDialog(
              title: Text('Benutzer verwalten: $email'),
              content: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Aktuelles Guthaben: €$currentBalance'),
                      if (role == 'Fahrgast') ...[
                        TextField(
                          controller: amountController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Betrag hinzufügen (€)'),
                        ),
                        const SizedBox(height: 10),
                        ElevatedButton(
                          onPressed: loading ? null : addBalance,
                          child: loading
                              ? const CircularProgressIndicator()
                              : const Text('Guthaben hinzufügen'),
                        ),
                        const Divider(),
                      ],
                      ElevatedButton(
                        onPressed: loading ? null : sendNewPassword,
                        child: loading
                            ? const CircularProgressIndicator()
                            : const Text('Neues Passwort setzen'),
                      ),
                      const Divider(),
                      const Text('Transaktionen'),
                      SizedBox(
                        height: 200,
                        child: StreamBuilder<QuerySnapshot>(
                          stream: FirebaseFirestore.instance
                              .collection('transactions')
                              .where('passenger', isEqualTo: email)
                              .snapshots(),
                          builder: (context, passengerSnap) {
                            return StreamBuilder<QuerySnapshot>(
                              stream: FirebaseFirestore.instance
                                  .collection('transactions')
                                  .where('driver', isEqualTo: email)
                                  .snapshots(),
                              builder: (context, driverSnap) {
                                if (passengerSnap.connectionState == ConnectionState.waiting ||
                                    driverSnap.connectionState == ConnectionState.waiting) {
                                  return const Center(child: CircularProgressIndicator());
                                }

                                final allDocs = [
                                  ...?passengerSnap.data?.docs,
                                  ...?driverSnap.data?.docs
                                ];

                                if (allDocs.isEmpty) {
                                  return const Text('Keine Transaktionen gefunden.');
                                }

                                return ListView(
                                  children: allDocs.map((doc) {
                                    final data = doc.data() as Map<String, dynamic>;
                                    return ListTile(
                                      leading: const Icon(Icons.payment),
                                      title: Text('Betrag: ${data['amount']} €'),
                                      subtitle: Text(
                                        'Fahrer: ${data['driver']}\nPassagier: ${data['passenger']}\nDatum: ${data['timestamp']}',
                                      ),
                                    );
                                  }).toList(),
                                );
                              },
                            );
                          },
                        ),
                      ),
                      if (dialogMessage.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            dialogMessage,
                            style: TextStyle(
                              color: dialogMessage.startsWith('Fehler') ? Colors.red : Colors.green,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Schließen'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> exportTransactionsToCSV(BuildContext context) async {
    try {
      final snapshot = await FirebaseFirestore.instance.collection('transactions').get();
      if (snapshot.docs.isEmpty) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Keine Transaktionen gefunden.')),
          );
        }
        return;
      }

      List<List<dynamic>> rows = [
        ['Fahrer', 'Passagier', 'Betrag (€)', 'Datum']
      ];
      for (var doc in snapshot.docs) {
        final data = doc.data();
        rows.add([
          data['driver'] ?? '',
          data['passenger'] ?? '',
          data['amount'] ?? '',
          data['timestamp']?.toString() ?? ''
        ]);
      }

      if (kIsWeb) {
        web_download.downloadCSV(rows);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('CSV-Datei wurde heruntergeladen.')),
          );
        }
      } else {
        var status = await Permission.storage.request();
        if (!status.isGranted) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Speicherberechtigung erforderlich')),
            );
          }
          return;
        }

        String csvData = const ListToCsvConverter().convert(rows);
        Directory? downloadsDir;
        if (Platform.isAndroid) {
          downloadsDir = Directory('/storage/emulated/0/Download');
        } else {
          downloadsDir = await getApplicationDocumentsDirectory();
        }
        final file = File('${downloadsDir.path}/transactions_report.csv');
        await file.writeAsString(csvData);

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('CSV-Datei gespeichert unter: ${file.path}')),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Fehler beim Erstellen der CSV-Datei: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Image.asset('assets/images/speyer_logo.png', height: 32),
            const SizedBox(width: 10),
            const Text('Admin Dashboard'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await FirebaseAuth.instance.signOut();
              if (context.mounted) {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (context) => const LoginPage()),
                      (route) => false,
                );
              }
            },
          )
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('➕ Neuen Benutzer erstellen', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            TextField(
              controller: emailController,
              decoration: const InputDecoration(labelText: 'E-Mail'),
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 16),
            DropdownButton<String>(
              value: selectedRole,
              items: const [
                DropdownMenuItem(value: 'Fahrgast', child: Text('Fahrgast')),
                DropdownMenuItem(value: 'Fahrer', child: Text('Fahrer*in')),
              ],
              onChanged: (value) {
                setState(() {
                  selectedRole = value!;
                });
              },
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: loading ? null : createUserSimple,
              child: loading
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text('Benutzer erstellen', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 20),
            if (tempPassword != null)
              Text('Temporäres Passwort: $tempPassword', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            if (message.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(message, style: TextStyle(color: message.contains('Fehler') ? Colors.red : Colors.green)),
              ),
            const Divider(height: 40),
            const Text('👥 Benutzerliste', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            StreamBuilder<QuerySnapshot>(
              stream: fetchUsersStream(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const CircularProgressIndicator();
                }

                final users = snapshot.data?.docs ?? [];
                if (users.isEmpty) return const Text('Keine Benutzer gefunden.');

                return ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: users.length,
                  itemBuilder: (context, index) {
                    final data = users[index].data() as Map<String, dynamic>;
                    return ListTile(
                      leading: Icon(data['role'] == 'Fahrer' ? Icons.drive_eta : Icons.person),
                      title: Text(data['email'] ?? 'Kein E-Mail'),
                      subtitle: Text('Rolle: ${data['role']} - Kontostand: ${data['balance']} €'),
                      onTap: () => showManageUserDialog(context, users[index].id, data['email'], (data['balance'] ?? 0).toDouble(),data['role']),
                    );
                  },
                );
              },
            ),
            const SizedBox(height: 30),
            ElevatedButton.icon(
              onPressed: () => exportTransactionsToCSV(context),
              icon: const Icon(Icons.download),
              label: const Text(
                'CSV herunterladen',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
