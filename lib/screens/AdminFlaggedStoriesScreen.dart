import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class AdminFlaggedStoriesScreen extends StatefulWidget {
  const AdminFlaggedStoriesScreen({super.key});

  @override
  State<AdminFlaggedStoriesScreen> createState() =>
      _AdminFlaggedStoriesScreenState();
}

class _AdminFlaggedStoriesScreenState extends State<AdminFlaggedStoriesScreen> {
  String selectedFilter = "Tümü";
  String searchQuery = "";

  final List<String> allCategories = [
    "Tümü",
    "🔞 Cinsel içerik",
    "❗ Nefret söylemi",
    "🚫 Taciz",
    "💔 Kendine zarar verme",
    "🛑 Çocuklara yönelik cinsel içerik",
    "⚠️ Tehdit içeren nefret söylemi",
    "🩸 Grafik şiddet",
    "🔪 Şiddet",
  ];

  Future<void> _banUserAndDeleteStories(String uid, String email) async {
    final bannedRef = FirebaseFirestore.instance.collection("banned_users");

    final existing = await bannedRef.doc(uid).get();
    if (existing.exists) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Bu kullanıcı zaten engellenmiş.")),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Kullanıcıyı Engelle"),
        content: const Text(
          "Bu kullanıcıyı engellemek ve tüm hikayelerini kalıcı olarak silmek istiyor musunuz?",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("İptal"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Engelle"),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      // 🔒 Kullanıcıyı yasakla
      await bannedRef.doc(uid).set({
        'uid': uid,
        'email': email,
        'bannedAt': FieldValue.serverTimestamp(),
      });

      // 🗑️ stories koleksiyonundaki hikayeleri sil
      final stories = await FirebaseFirestore.instance
          .collection("stories")
          .where("uid", isEqualTo: uid)
          .get();
      for (var doc in stories.docs) {
        await doc.reference.delete();
      }

      // 🗑️ flagged_stories koleksiyonundaki hikayeleri sil
      final flagged = await FirebaseFirestore.instance
          .collection("flagged_stories")
          .where("uid", isEqualTo: uid)
          .get();
      for (var doc in flagged.docs) {
        await doc.reference.delete();
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Kullanıcı engellendi ve tüm hikayeleri silindi."),
        ),
      );
    } catch (e) {
      print("🚫 Hata: $e");
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Hata: ${e.toString()}")));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Uygunsuz Hikayeler")),
      body: Column(
        children: [
          const SizedBox(height: 8),

          // Kategori filtresi
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButtonFormField<String>(
              value: selectedFilter,
              decoration: const InputDecoration(
                labelText: "Kategori Filtresi",
                border: OutlineInputBorder(),
              ),
              items: allCategories.map((cat) {
                return DropdownMenuItem(value: cat, child: Text(cat));
              }).toList(),
              onChanged: (val) {
                if (val != null) {
                  setState(() => selectedFilter = val);
                }
              },
            ),
          ),

          const SizedBox(height: 8),

          // Arama kutusu
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              decoration: const InputDecoration(
                hintText: "Takma ada göre ara...",
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
              onChanged: (value) {
                setState(() {
                  searchQuery = value.trim().toLowerCase();
                });
              },
            ),
          ),

          const SizedBox(height: 8),

          // Veri listesi
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection("flagged_stories")
                  .orderBy("timestamp", descending: true)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(child: Text("Bir hata oluştu"));
                }

                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final filteredDocs = snapshot.data!.docs.where((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  final flagged = data['flaggedCategories'] as List<dynamic>;
                  final displayName = (data["displayName"] ?? "")
                      .toString()
                      .toLowerCase();

                  final categoryMatch =
                      selectedFilter == "Tümü" ||
                      flagged.contains(selectedFilter);
                  final nameMatch = displayName.contains(searchQuery);

                  return categoryMatch && nameMatch;
                }).toList();

                if (filteredDocs.isEmpty) {
                  return const Center(child: Text("Hiçbir içerik bulunamadı."));
                }

                return ListView.builder(
                  itemCount: filteredDocs.length,
                  itemBuilder: (context, index) {
                    final data =
                        filteredDocs[index].data() as Map<String, dynamic>;
                    final uid = data["uid"] ?? "";
                    final email = data["email"] ?? "";

                    return Card(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              data["content"] ?? "",
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text("🧑‍💻 ${data["displayName"]}"),
                            Text("📂 UID: $uid"),
                            Text("📧 Email: $email"),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 6,
                              children: (data['flaggedCategories'] as List)
                                  .map<Widget>(
                                    (cat) => Chip(
                                      label: Text(
                                        cat.toString(),
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      backgroundColor: Colors.red[100],
                                    ),
                                  )
                                  .toList(),
                            ),
                            const SizedBox(height: 6),
                            Align(
                              alignment: Alignment.centerRight,
                              child: ElevatedButton.icon(
                                onPressed: () =>
                                    _banUserAndDeleteStories(uid, email),
                                icon: const Icon(Icons.block),
                                label: const Text("Engelle ve Sil"),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.red,
                                  foregroundColor: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
