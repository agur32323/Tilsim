import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AllStoriesAdminScreen extends StatelessWidget {
  const AllStoriesAdminScreen({super.key});

  Future<void> _deleteStory(String storyId) async {
    await FirebaseFirestore.instance
        .collection('stories')
        .doc(storyId)
        .delete();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Tüm Hikayeler (Admin)")),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('stories')
            .orderBy('timestamp', descending: true) // 🔁 Doğru alan
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text("Bir hata oluştu"));
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final stories = snapshot.data!.docs;

          if (stories.isEmpty) {
            return const Center(child: Text("Hiç hikaye bulunamadı"));
          }

          return ListView.builder(
            itemCount: stories.length,
            itemBuilder: (context, index) {
              final story = stories[index].data() as Map<String, dynamic>;
              final storyId = stories[index].id;

              final content = story['content'] ?? '';
              final displayName = story['displayName'] ?? 'Bilinmiyor';
              final timestamp = (story['timestamp'] as Timestamp?)?.toDate();

              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                color: Colors.grey[900],
                child: ListTile(
                  title: Text(
                    "Yazar: $displayName",
                    style: const TextStyle(color: Colors.white),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Text(
                        "İçerik: $content",
                        style: const TextStyle(color: Colors.white70),
                      ),
                      const SizedBox(height: 4),
                      if (timestamp != null)
                        Text(
                          "Tarih: ${timestamp.toString()}",
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red),
                    onPressed: () async {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text("Hikaye Sil"),
                          content: const Text(
                            "Bu hikaye silinsin mi? Bu işlem geri alınamaz.",
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: const Text("İptal"),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: const Text("Sil"),
                            ),
                          ],
                        ),
                      );

                      if (confirm == true) {
                        await _deleteStory(storyId);
                      }
                    },
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
