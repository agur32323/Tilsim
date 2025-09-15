import 'package:cloud_firestore/cloud_firestore.dart';

class Story {
  final String uid;
  final String displayName;
  final String content;
  final DateTime timestamp;

  Story({
    required this.uid,
    required this.displayName,
    required this.content,
    required this.timestamp,
  });

  factory Story.fromMap(Map<String, dynamic> data) {
    return Story(
      uid: data['uid'],
      displayName: data['displayName'],
      content: data['content'],
      timestamp: (data['timestamp'] as Timestamp).toDate(),
    );
  }
}
