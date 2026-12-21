import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';
import 'package:chewie/chewie.dart';
import 'package:path_provider/path_provider.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:image_picker/image_picker.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AuraFilmApp());
}

class AuraFilmApp extends StatelessWidget {
  const AuraFilmApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AuraFilm AI',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(
        brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        primaryColor: const Color(0xFF7C3AED),
        colorScheme: const ColorScheme.light(
          primary: Color(0xFF7C3AED),
          secondary: Color(0xFF6366F1),
          surface: Colors.white,
          onSurface: Color(0xFF0F172A),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Color(0xFF0F172A),
          elevation: 0,
          systemOverlayStyle: SystemUiOverlayStyle.dark,
        ),
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF090D16),
        primaryColor: const Color(0xFF8B5CF6),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF8B5CF6),
          secondary: Color(0xFF818CF8),
          surface: Color(0xFF111827),
          onSurface: Colors.white,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF111827),
          foregroundColor: Colors.white,
          elevation: 0,
          systemOverlayStyle: SystemUiOverlayStyle.light,
        ),
      ),
      home: const MainAppScreen(),
    );
  }
}

class ChatSession {
  String id;
  String title;
  DateTime timestamp;
  List<ChatMessage> messages;

  ChatSession({
    required this.id,
    required this.title,
    required this.timestamp,
    required this.messages,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'timestamp': timestamp.toIso8601String(),
    'messages': messages.map((m) => m.toJson()).toList(),
  };

  factory ChatSession.fromJson(Map<String, dynamic> json) => ChatSession(
    id: json['id'],
    title: json['title'],
    timestamp: DateTime.parse(json['timestamp']),
    messages: (json['messages'] as List).map((m) => ChatMessage.fromJson(m)).toList(),
  );
}

class ChatMessage {
  final bool isUser;
  String text;
  String? videoUrl;
  String? vaultPath; // গোপন .aura ফাইল পাথ
  String? selectedImagePath;
  bool isThinking;
  String? pendingJobId;
  int progressPercent;
  String? progressText;
  Map<String, dynamic>? proposedPlan; // এআই প্রপোজাল ডাটা
  bool planHandled;

  ChatMessage({
    required this.isUser,
    required this.text,
    this.videoUrl,
    this.vaultPath,
    this.selectedImagePath,
    this.isThinking = false,
    this.pendingJobId,
    this.progressPercent = 0,
    this.progressText,
    this.proposedPlan,
    this.planHandled = false,
  });

  Map<String, dynamic> toJson() => {
    'isUser': isUser,
    'text': text,
    'videoUrl': videoUrl,
    'vaultPath': vaultPath,
    'selectedImagePath': selectedImagePath,
    'pendingJobId': pendingJobId,
    'progressPercent': progressPercent,
    'progressText': progressText,
    'proposedPlan': proposedPlan,
    'planHandled': planHandled,
  };

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
    isUser: json['isUser'] ?? false,
    text: json['text'] ?? '',
    videoUrl: json['videoUrl'],
    vaultPath: json['vaultPath'],
    selectedImagePath: json['selectedImagePath'],
    pendingJobId: json['pendingJobId'],
    progressPercent: json['progressPercent'] ?? 0,
    progressText: json['progressText'],
    proposedPlan: json['proposedPlan'] != null ? Map<String, dynamic>.from(json['proposedPlan']) : null,
    planHandled: json['planHandled'] ?? false,
  );
}

class MainAppScreen extends StatefulWidget {
  const MainAppScreen({super.key});

  @override
  State<MainAppScreen> createState() => _MainAppScreenState();
}

class _MainAppScreenState extends State<MainAppScreen> {
  final TextEditingController _promptController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ImagePicker _picker = ImagePicker();

  final String _backendUrl = "https://mparvezmosharof86-byte--pure-video-ai-fastapi-app.us-east.modal.run";
  String _deviceId = "loading...";
  String _userEmail = "user@aurafilm.ai";
  int _secondsLeft = 10;
  bool _isSending = false;
  File? _attachedImage;

  List<ChatSession> _sessions = [];
  late ChatSession _currentSession;
  final Map<String, Timer> _activePollers = {};

  final List<Map<String, String>> _suggestions = [
    {"icon": "🎨", "title": "৩ডি কার্টুন গল্প", "prompt": "৩ডি কার্টুন স্টাইলে একটি ছোট ছেলে ও তার পোষা বিড়ালের মজার বন্ধুত্বের ভিডিও বানাও"},
    {"icon": "🌆", "title": "নিয়ন সাইবারপাঙ্ক", "prompt": "বৃষ্টির রাতে নিয়ন আলোর শহরের রাস্তায় একটি স্পোর্টস কার ছুটে চলার সিনেমাটিক ভিডিও"},
    {"icon": "🏔️", "title": "প্রকৃতি ও ঈগল", "prompt": "বরফ ঢাকা পাহাড়ের চূড়ার ওপর দিয়ে উড়ে যাওয়া সোনালী ঈগলের ড্রোন শট ভিডিও"},
    {"icon": "✨", "title": "ছবিতে প্রাণ আনুন", "prompt": "আমার আপলোড করা ছবিটিতে বাস্তবসম্মত মুভমেন্ট ও সিনেমাটিক আলো যোগ করো"},
  ];

  @override
  void initState() {
    super.initState();
    _currentSession = _buildEmptySession();
    _sessions.add(_currentSession);
    _loadSavedSessions();
    _initDeviceAndStatus();
  }

  @override
  void dispose() {
    for (var t in _activePollers.values) {
      t.cancel();
    }
    super.dispose();
  }

  ChatSession _buildEmptySession() {
    return ChatSession(
      id: "session_${DateTime.now().millisecondsSinceEpoch}",
      title: "নতুন চ্যাট",
      timestamp: DateTime.now(),
      messages: [
        ChatMessage(
          isUser: false,
          text: "স্বাগতম AuraFilm AI তে! 🎬\nআমি আপনার এআই ভিডিও ডিরেক্টর। নিচে যেকোনো আইডিয়া সিলেক্ট করুন অথবা নিজের ভাষায় লিখে বা ছবি দিয়ে ভিডিও বানানোর নির্দেশ দিন!",
        )
      ],
    );
  }

  void _createNewSession() {
    final newSession = _buildEmptySession();
    setState(() {
      _currentSession = newSession;
      _sessions.insert(0, _currentSession);
      _attachedImage = null;
    });
    _saveSessions();
  }

  Future<void> _loadSavedSessions() async {
    final prefs = await SharedPreferences.getInstance();
    final data = prefs.getString("saved_sessions_v2");
    if (data != null) {
      try {
        final List decoded = jsonDecode(data);
        if (decoded.isNotEmpty) {
          setState(() {
            _sessions = decoded.map((s) => ChatSession.fromJson(s)).toList();
            _currentSession = _sessions.first;
          });
          _resumePendingJobs();
          return;
        }
      } catch (_) {}
    }
  }

  Future<void> _saveSessions() async {
    // নিশ্চিত করা যে বর্তমান সেশনটি সবসময় লিস্টে আছে
    if (!_sessions.any((s) => s.id == _currentSession.id)) {
      _sessions.insert(0, _currentSession);
    }
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_sessions.map((s) => s.toJson()).toList());
    await prefs.setString("saved_sessions_v2", encoded);
  }

  void _resumePendingJobs() {
    for (var session in _sessions) {
      for (var msg in session.messages) {
        if (msg.pendingJobId != null && msg.videoUrl == null) {
          _startPollingJob(session, msg, msg.pendingJobId!);
        }
      }
    }
  }

  Future<void> _deleteSession(int index) async {
    final target = _sessions[index];
    final isCurrent = target.id == _currentSession.id;

    // চ্যাটের সাথে যুক্ত সব গোপন .aura ফাইল ফোন থেকে মুছে ফেলা
    for (var msg in target.messages) {
      if (msg.vaultPath != null) {
        try {
          final f = File(msg.vaultPath!);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }

    setState(() {
      _sessions.removeAt(index);
      if (_sessions.isEmpty) {
        _currentSession = _buildEmptySession();
        _sessions.insert(0, _currentSession); // হিস্ট্রিতে সাথে সাথে যুক্ত!
      } else if (isCurrent) {
        _currentSession = _sessions.first;
      }
    });
    await _saveSessions();
  }

  Future<void> _initDeviceAndStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final deviceInfo = DeviceInfoPlugin();
    String devId = "device_${DateTime.now().millisecondsSinceEpoch}";

    try {
      if (Platform.isAndroid) {
        final androidInfo = await deviceInfo.androidInfo;
        devId = androidInfo.id;
      }
    } catch (_) {}

    setState(() {
      _deviceId = devId;
      _userEmail = prefs.getString("email") ?? "user_${devId.substring(0, 6)}@gmail.com";
    });
    _fetchUserStatus();
  }

  Future<void> _fetchUserStatus() async {
    try {
      final res = await http.post(
        Uri.parse("$_backendUrl/user-status"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"user_id": _deviceId, "user_email": _userEmail}),
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        setState(() {
          _secondsLeft = data["seconds_remaining_today"] ?? 0;
        });
      }
    } catch (_) {}
  }

  void _showMediaPickerSheet(BuildContext context, bool isDark) {
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF111827) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.withAlpha(80), borderRadius: BorderRadius.circular(2))),
                const SizedBox(height: 16),
                Text("ছবি সিলেক্ট করুন (Image-to-Video)", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: isDark ? Colors.white : Colors.black87)),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildMediaOption(Icons.camera_alt_rounded, "ক্যামেরা", const Color(0xFF7C3AED), () => _pickImage(ImageSource.camera)),
                    _buildMediaOption(Icons.photo_library_rounded, "গ্যালারি", const Color(0xFF4F46E5), () => _pickImage(ImageSource.gallery)),
                    _buildMediaOption(Icons.folder_open_rounded, "ফাইল", const Color(0xFF059669), () => _pickImage(ImageSource.gallery)),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMediaOption(IconData icon, String label, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: () {
        Navigator.pop(context);
        onTap();
      },
      child: Column(
        children: [
          CircleAvatar(radius: 28, backgroundColor: color.withAlpha(40), child: Icon(icon, color: color, size: 28)),
          const SizedBox(height: 8),
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? file = await _picker.pickImage(source: source, imageQuality: 85);
      if (file != null) setState(() => _attachedImage = File(file.path));
    } catch (_) {}
  }

  // ফ্রি ক্রেডিট পপ-আপ (আপাতত শো হিসেবে ১টি টাস্ক)
  void _showFreeCreditsSheet(BuildContext context, bool isDark) {
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF111827) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text("🎁 ফ্রি ক্রেডিট অর্জন করুন", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: const Color(0xFF7C3AED).withAlpha(30), borderRadius: BorderRadius.circular(12)),
                      child: Text("ব্যালেন্স: $_secondsLeft s", style: const TextStyle(color: Color(0xFF7C3AED), fontWeight: FontWeight.bold, fontSize: 12)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text("নিচের টাস্কগুলো সম্পন্ন করে বিনামূল্যে ভিডিও তৈরির সেকেন্ড সংগ্রহ করুন:", style: TextStyle(fontSize: 12, color: isDark ? Colors.grey : Colors.black54)),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF7C3AED).withAlpha(80)),
                  ),
                  child: Row(
                    children: [
                      const CircleAvatar(backgroundColor: Color(0xFF7C3AED), child: Icon(Icons.play_arrow_rounded, color: Colors.white)),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text("১টি ভিডিও বিজ্ঞাপন দেখুন", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            Text("+১ সেকেন্ড ফ্রি ভিডিও ক্রেডিট পাবেন", style: TextStyle(fontSize: 11, color: Colors.green)),
                          ],
                        ),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF7C3AED), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                        onPressed: () {
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text("⏳ বিজ্ঞাপন লোড হচ্ছে... (AdMob সেটআপের পর এখানে সরাসরি অ্যাড চলবে)"),
                              duration: Duration(seconds: 3),
                            ),
                          );
                        },
                        child: const Text("Watch", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _sendMessage([String? overridePrompt]) async {
    final rawText = overridePrompt ?? _promptController.text.trim();
    if (rawText.isEmpty && _attachedImage == null) return;
    if (_isSending) return;

    final String userPrompt = rawText.isEmpty ? "এই ছবিটি দিয়ে একটি সুন্দর সিনেমাটিক ভিডিও তৈরি করো" : rawText;
    final File? imageFile = _attachedImage;

    // সেশন হিস্ট্রিতে নিশ্চিতভাবে সেভ করা
    if (!_sessions.any((s) => s.id == _currentSession.id)) {
      _sessions.insert(0, _currentSession);
    }
    if (_currentSession.title == "নতুন চ্যাট") {
      _currentSession.title = userPrompt.length > 22 ? "${userPrompt.substring(0, 22)}..." : userPrompt;
    }

    // পূর্বের চ্যাট হিস্ট্রি সংগ্রহ (এআই মেমোরির জন্য)
    final historyPayload = _currentSession.messages
        .where((m) => !m.isThinking)
        .map((m) => {"isUser": m.isUser, "text": m.text})
        .toList();

    setState(() {
      _isSending = true;
      _currentSession.messages.add(ChatMessage(
        isUser: true,
        text: userPrompt,
        selectedImagePath: imageFile?.path,
      ));
      _currentSession.messages.add(ChatMessage(
        isUser: false,
        text: "চিন্তা করছে...",
        isThinking: true,
      ));
      _promptController.clear();
      _attachedImage = null;
    });
    _saveSessions();
    _scrollToBottom();

    try {
      final res = await http.post(
        Uri.parse("$_backendUrl/interact"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "user_id": _deviceId,
          "user_email": _userEmail,
          "message": userPrompt,
          "history": historyPayload,
          "has_image": imageFile != null,
        }),
      );

      _currentSession.messages.removeWhere((m) => m.isThinking);

      if (res.statusCode == 200) {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        final intent = data["intent"] ?? "chat";
        final replyMsg = data["reply_message"] ?? "";
        setState(() {
          _secondsLeft = data["seconds_remaining_today"] ?? _secondsLeft;
        });

        if (intent == "plan_video") {
          data["original_prompt"] = userPrompt;
          data["attached_image_path"] = imageFile?.path;
          setState(() {
            _currentSession.messages.add(ChatMessage(
              isUser: false,
              text: replyMsg,
              proposedPlan: data,
              planHandled: false,
            ));
          });
        } else {
          setState(() {
            _currentSession.messages.add(ChatMessage(isUser: false, text: replyMsg));
          });
        }
      } else {
        final err = jsonDecode(utf8.decode(res.bodyBytes));
        setState(() {
          _currentSession.messages.add(ChatMessage(isUser: false, text: "⚠️ ${err['detail'] ?? 'সমস্যা হয়েছে'}"));
        });
      }
    } catch (e) {
      _currentSession.messages.removeWhere((m) => m.isThinking);
      setState(() {
        _currentSession.messages.add(ChatMessage(isUser: false, text: "❌ নেটওয়ার্ক ত্রুটি: সার্ভারের সাথে সংযোগ করা যায়নি।"));
      });
    } finally {
      setState(() => _isSending = false);
      _saveSessions();
      _scrollToBottom();
    }
  }

  Future<void> _confirmAndStartJob(ChatMessage planMsg) async {
    final plan = planMsg.proposedPlan;
    if (plan == null || planMsg.planHandled) return;

    setState(() {
      planMsg.planHandled = true;
    });

    final int dur = plan["final_seconds"] ?? 10;
    final List scenes = plan["scenes"] ?? [plan["original_prompt"]];
    final String? imgPath = plan["attached_image_path"];

    String? imgB64;
    if (imgPath != null && await File(imgPath).exists()) {
      final bytes = await File(imgPath).readAsBytes();
      imgB64 = "data:image/jpeg;base64,${base64Encode(bytes)}";
    }

    final jobMsg = ChatMessage(
      isUser: false,
      text: "🚀 ব্যাকগ্রাউন্ডে আপনার $dur সেকেন্ডের সিনেমাটিক ভিডিও তৈরি শুরু হয়েছে! আপনি চাইলে অ্যাপ কেটে অন্য কাজ করতে পারেন।",
      progressPercent: 5,
      progressText: "Starting cloud engine...",
    );

    setState(() {
      _currentSession.messages.add(jobMsg);
    });
    _saveSessions();
    _scrollToBottom();

    try {
      final res = await http.post(
        Uri.parse("$_backendUrl/start-video-job"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "user_id": _deviceId,
          "user_email": _userEmail,
          "original_prompt": plan["original_prompt"] ?? "AI Video",
          "scenes": scenes,
          "duration_seconds": dur,
          "image_url": imgB64,
          "notif_title": plan["notif_title"] ?? "🎬 AuraFilm AI",
          "notif_body": plan["notif_body"] ?? "আপনার ভিডিও তৈরি সম্পন্ন হয়েছে!",
        }),
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        final jobId = data["job_id"];
        setState(() {
          _secondsLeft = data["seconds_remaining_today"] ?? _secondsLeft;
          jobMsg.pendingJobId = jobId;
        });
        await _saveSessions();
        _startPollingJob(_currentSession, jobMsg, jobId);
      } else {
        final err = jsonDecode(utf8.decode(res.bodyBytes));
        setState(() {
          jobMsg.text = "❌ শুরু করা যায়নি: ${err['detail']}";
          jobMsg.progressPercent = 0;
        });
        _saveSessions();
      }
    } catch (e) {
      setState(() {
        jobMsg.text = "❌ নেটওয়ার্ক সমস্যা হয়েছে।";
      });
      _saveSessions();
    }
  }

  void _startPollingJob(ChatSession session, ChatMessage msg, String jobId) {
    _activePollers[jobId]?.cancel();
    _activePollers[jobId] = Timer.periodic(const Duration(seconds: 4), (timer) async {
      try {
        final res = await http.get(Uri.parse("$_backendUrl/job-status/$jobId"));
        if (res.statusCode == 200) {
          final data = jsonDecode(utf8.decode(res.bodyBytes));
          final status = data["status"];
          final int pct = data["progress_percent"] ?? msg.progressPercent;
          final String pText = data["progress_text"] ?? "";

          if (status == "completed" && data["video_url"] != null) {
            timer.cancel();
            _activePollers.remove(jobId);

            // অটো-ডাউনলোড করে গোপন .aura ভল্ট ফাইলে সেভ করা
            final vaultFile = await _saveToHiddenVault(data["video_url"], jobId);

            if (mounted) {
              setState(() {
                msg.pendingJobId = null;
                msg.progressPercent = 100;
                msg.text = "✅ আপনার ভিডিওটি সম্পূর্ণ তৈরি হয়ে গেছে!";
                msg.videoUrl = data["video_url"];
                msg.vaultPath = vaultFile;
              });
              _saveSessions();
              _scrollToBottom();
            }
          } else if (status == "failed") {
            timer.cancel();
            _activePollers.remove(jobId);
            if (mounted) {
              setState(() {
                msg.pendingJobId = null;
                msg.text = "❌ দুঃখিত, ভিডিও তৈরিতে সমস্যা হয়েছে: $pText";
              });
              _saveSessions();
            }
          } else {
            if (mounted) {
              setState(() {
                msg.progressPercent = pct;
                msg.progressText = pText;
              });
            }
          }
        }
      } catch (_) {}
    });
  }

  // গোপন ফাইল হিসেবে অ্যাপের নিজস্ব মেমরিতে সেভ (.aura)
  Future<String?> _saveToHiddenVault(String url, String jobId) async {
    try {
      final response = await http.get(Uri.parse(url));
      final dir = await getApplicationDocumentsDirectory();
      final vaultDir = Directory("${dir.path}/vault");
      if (!await vaultDir.exists()) await vaultDir.create(recursive: true);
      final file = File("${vaultDir.path}/aurafilm_$jobId.aura");
      await file.writeAsBytes(response.bodyBytes);
      return file.path;
    } catch (_) {
      return null;
    }
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 120), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _showPrivacyPolicy(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(children: [Icon(Icons.privacy_tip_outlined, color: Color(0xFF7C3AED)), SizedBox(width: 8), Text("প্রাইভেসি পলিসি")]),
        content: const SingleChildScrollView(
          child: Text(
            "AuraFilm AI ব্যবহারকারীর গোপনীয়তাকে সর্বোচ্চ গুরুত্ব দেয়।\n\n"
            "১. ডাটা নিরাপত্তা: আপনার লেখা প্রম্পট ও ছবি শুধুমাত্র ভিডিও তৈরির কাজে ব্যবহৃত হয়।\n"
            "২. গোপন স্টোরেজ: ১ মিনিটের বেশি দৈর্ঘ্যের ভিডিও ফোনের নিজস্ব প্রাইভেট স্টোরেজে সুরক্ষিত থাকে এবং ক্লাউড সার্ভার থেকে মুছে যায়।\n"
            "৩. থার্ড-পার্টি শেয়ারিং: কোনো ব্যক্তিগত তথ্য তৃতীয় পক্ষের সাথে বিক্রি বা শেয়ার করা হয় না।\n"
            "৪. প্লেস্টোর কমপ্লায়েন্স: অ্যাপটি Google Play নীতিমালা সম্পূর্ণ মেনে চলে।",
            style: TextStyle(fontSize: 13, height: 1.5),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("বুঝেছি", style: TextStyle(fontWeight: FontWeight.bold)))],
      ),
    );
  }

  void _showHelpCenter(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(children: [Icon(Icons.help_outline_rounded, color: Color(0xFF4F46E5)), SizedBox(width: 8), Text("হেল্প সেন্টার")]),
        content: const SingleChildScrollView(
          child: Text(
            "💡 দারুণ ভিডিও তৈরির কৌশল:\n"
            "• গল্প বা দৃশ্যের বর্ণনা নিজের ভাষায় স্পষ্টভাবে লিখুন।\n"
            "• এআই আপনার কথা অনুযায়ী সময় নির্ধারণ করে অনুমতি নেবে।\n"
            "• ভিডিও তৈরি শুরু হলে অ্যাপ বন্ধ করলেও কাজ চলতে থাকবে।\n\n"
            "📧 সাপোর্ট ইমেইল: support@aurafilm.ai",
            style: TextStyle(fontSize: 13, height: 1.5),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("ঠিক আছে", style: TextStyle(fontWeight: FontWeight.bold)))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final showSuggestions = _currentSession.messages.length <= 1;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF7C3AED), Color(0xFF4F46E5)]), borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.movie_filter_rounded, size: 18, color: Colors.white),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("AuraFilm AI", style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: isDark ? Colors.white : const Color(0xFF0F172A))),
                Text("AI Video Director", style: TextStyle(fontSize: 9, color: isDark ? Colors.grey : const Color(0xFF64748B))),
              ],
            ),
          ],
        ),
        actions: [
          // ক্রেডিট ব্যাজ
          Container(
            margin: const EdgeInsets.symmetric(vertical: 12),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF064E3B) : const Color(0xFFDCFCE7),
              border: Border.all(color: isDark ? const Color(0xFF059669) : const Color(0xFF86EFAC)),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Icon(Icons.timer_outlined, size: 12, color: isDark ? const Color(0xFF34D399) : const Color(0xFF16A34A)),
                const SizedBox(width: 3),
                Text("$_secondsLeft s", style: TextStyle(color: isDark ? const Color(0xFF34D399) : const Color(0xFF16A34A), fontWeight: FontWeight.bold, fontSize: 11)),
              ],
            ),
          ),
          // 🎁 ফ্রি ক্রেডিট বাটন
          IconButton(
            icon: const Icon(Icons.card_giftcard_rounded, color: Colors.amber, size: 22),
            tooltip: "ফ্রি ক্রেডিট",
            onPressed: () => _showFreeCreditsSheet(context, isDark),
          ),
          // + নিউ চ্যাট বাটন
          IconButton(
            icon: const Icon(Icons.add_circle_outline_rounded, color: Color(0xFF7C3AED), size: 24),
            tooltip: "নতুন চ্যাট",
            onPressed: _createNewSession,
          ),
        ],
      ),
      drawer: Drawer(
        backgroundColor: isDark ? const Color(0xFF111827) : Colors.white,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF7C3AED), Color(0xFF4F46E5)]), borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.movie_creation_outlined, color: Colors.white, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("AuraFilm AI", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: isDark ? Colors.white : Colors.black87)),
                        Text("চ্যাট হিস্ট্রি ও সেটিংস", style: TextStyle(fontSize: 11, color: isDark ? Colors.grey : Colors.black54)),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text("চ্যাট হিস্ট্রি", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey)),
                    GestureDetector(
                      onTap: () {
                        Navigator.pop(context);
                        _createNewSession();
                      },
                      child: const Text("+ নতুন চ্যাট", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF7C3AED))),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: _sessions.length,
                  itemBuilder: (ctx, i) {
                    final session = _sessions[i];
                    final isCurrent = session.id == _currentSession.id;
                    return ListTile(
                      dense: true,
                      leading: Icon(Icons.chat_bubble_outline_rounded, size: 18, color: isCurrent ? const Color(0xFF7C3AED) : Colors.grey),
                      title: Text(
                        session.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal, color: isCurrent ? const Color(0xFF7C3AED) : (isDark ? Colors.white70 : Colors.black87)),
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Colors.grey),
                        onPressed: () => _deleteSession(i),
                      ),
                      onTap: () {
                        setState(() => _currentSession = session);
                        Navigator.pop(context);
                      },
                    );
                  },
                ),
              ),
              const Divider(height: 1),
              ListTile(leading: const Icon(Icons.privacy_tip_outlined, size: 20), title: const Text("প্রাইভেসি পলিসি", style: TextStyle(fontSize: 13)), onTap: () { Navigator.pop(context); _showPrivacyPolicy(context); }),
              ListTile(leading: const Icon(Icons.help_outline_rounded, size: 20), title: const Text("হেল্প সেন্টার", style: TextStyle(fontSize: 13)), onTap: () { Navigator.pop(context); _showHelpCenter(context); }),
              Padding(padding: const EdgeInsets.all(16), child: Text("Version 1.2.0 (Wan 2.2 AI Engine)", style: TextStyle(fontSize: 11, color: Colors.grey.withAlpha(150)))),
            ],
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(16),
              itemCount: _currentSession.messages.length + (showSuggestions ? 1 : 0),
              itemBuilder: (context, i) {
                if (showSuggestions && i == _currentSession.messages.length) {
                  return _buildSuggestionCards(isDark);
                }
                return _buildChatBubble(_currentSession.messages[i], isDark);
              },
            ),
          ),
          if (_attachedImage != null) _buildImagePreviewBar(isDark),
          _buildInputBar(isDark),
        ],
      ),
    );
  }

  Widget _buildSuggestionCards(bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text("🔥 জনপ্রিয় আইডিয়া (ট্যাপ করে শুরু করুন):", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey)),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _suggestions.map((s) {
              return GestureDetector(
                onTap: () => _sendMessage(s["prompt"]),
                child: Container(
                  width: (MediaQuery.of(context).size.width - 42) / 2,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s["icon"]!, style: const TextStyle(fontSize: 20)),
                      const SizedBox(height: 6),
                      Text(s["title"]!, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isDark ? Colors.white : Colors.black87)),
                      const SizedBox(height: 2),
                      Text(s["prompt"]!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.grey)),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildImagePreviewBar(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
      child: Row(
        children: [
          ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.file(_attachedImage!, width: 44, height: 44, fit: BoxFit.cover)),
          const SizedBox(width: 10),
          const Expanded(child: Text("ছবি যুক্ত হয়েছে (Image-to-Video রেডি)", style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500))),
          IconButton(icon: const Icon(Icons.close_rounded, size: 18, color: Colors.grey), onPressed: () => setState(() => _attachedImage = null)),
        ],
      ),
    );
  }

  Widget _buildChatBubble(ChatMessage msg, bool isDark) {
    final bubbleBg = msg.isUser ? const Color(0xFF7C3AED) : (isDark ? const Color(0xFF1E293B) : Colors.white);
    final textColor = msg.isUser ? Colors.white : (isDark ? Colors.white : const Color(0xFF0F172A));

    return Align(
      alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(14),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.84),
        decoration: BoxDecoration(
          color: bubbleBg,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [BoxShadow(color: Colors.black.withAlpha(isDark ? 50 : 15), blurRadius: 8, offset: const Offset(0, 2))],
          border: (!msg.isUser && !isDark) ? Border.all(color: const Color(0xFFE2E8F0)) : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (msg.selectedImagePath != null && File(msg.selectedImagePath!).existsSync()) ...[
              ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.file(File(msg.selectedImagePath!), height: 120, width: double.infinity, fit: BoxFit.cover)),
              const SizedBox(height: 8),
            ],
            Text(msg.text, style: TextStyle(color: textColor, fontSize: 14, height: 1.45)),
            if (msg.isThinking) ...[
              const SizedBox(height: 10),
              const Center(child: SpinKitThreeBounce(color: Color(0xFF7C3AED), size: 20)),
            ],
            // এআই প্রপোজাল বাটন
            if (msg.proposedPlan != null && !msg.planHandled) ...[
              const SizedBox(height: 12),
              if (msg.proposedPlan!["can_proceed"] == true)
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF7C3AED), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                        icon: const Icon(Icons.movie_creation_rounded, size: 16),
                        label: const Text("তৈরি শুরু করুন", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        onPressed: () => _confirmAndStartJob(msg),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.grey, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                      onPressed: () {
                        setState(() => msg.planHandled = true);
                        _saveSessions();
                      },
                      child: const Text("বাতিল", style: TextStyle(fontSize: 12)),
                    ),
                  ],
                )
              else
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.amber, foregroundColor: Colors.black, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                  icon: const Icon(Icons.card_giftcard_rounded, size: 16),
                  label: const Text("ফ্রি ক্রেডিট নিন", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  onPressed: () => _showFreeCreditsSheet(context, isDark),
                ),
            ],
            // ব্যাকগ্রাউন্ড লাইভ প্রগ্রেস বার
            if (msg.pendingJobId != null && msg.videoUrl == null) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(value: msg.progressPercent / 100.0, minHeight: 8, backgroundColor: Colors.grey.withAlpha(50), color: const Color(0xFF7C3AED)),
              ),
              const SizedBox(height: 6),
              Text("${msg.progressPercent}% • ${msg.progressText ?? 'প্রসেসিং চলছে...'}", style: const TextStyle(fontSize: 11, color: Colors.purpleAccent, fontWeight: FontWeight.bold)),
            ],
            // সম্পন্ন ভিডিও প্লেয়ার (.aura ফাইল থেকে)
            if (msg.vaultPath != null || msg.videoUrl != null) ...[
              const SizedBox(height: 12),
              VideoPlayerBubble(
                vaultPath: msg.vaultPath,
                videoUrl: msg.videoUrl,
                isDark: isDark,
                onCached: (path) {
                  msg.vaultPath = path;
                  _saveSessions();
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInputBar(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF111827) : Colors.white,
        border: Border(top: BorderSide(color: isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0))),
      ),
      child: SafeArea(
        child: Row(
          children: [
            IconButton(
              icon: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(color: isDark ? const Color(0xFF1F2937) : const Color(0xFFF1F5F9), shape: BoxShape.circle),
                child: const Icon(Icons.add_a_photo_rounded, size: 20, color: Color(0xFF7C3AED)),
              ),
              onPressed: () => _showMediaPickerSheet(context, isDark),
            ),
            Expanded(
              child: TextField(
                controller: _promptController,
                style: TextStyle(color: isDark ? Colors.white : const Color(0xFF0F172A), fontSize: 14),
                decoration: InputDecoration(
                  hintText: "এআই-এর সাথে কথা বলুন বা ভিডিও বর্ণনা দিন...",
                  hintStyle: TextStyle(color: isDark ? Colors.grey : const Color(0xFF94A3B8), fontSize: 13),
                  border: InputBorder.none,
                  filled: true,
                  fillColor: isDark ? const Color(0xFF1F2937) : const Color(0xFFF1F5F9),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: Color(0xFF7C3AED))),
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton(
              icon: _isSending ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF7C3AED))) : const Icon(Icons.send_rounded, color: Color(0xFF7C3AED)),
              onPressed: _isSending ? null : () => _sendMessage(),
            ),
          ],
        ),
      ),
    );
  }
}

class VideoPlayerBubble extends StatefulWidget {
  final String? vaultPath;
  final String? videoUrl;
  final bool isDark;
  final Function(String)? onCached;

  const VideoPlayerBubble({super.key, this.vaultPath, this.videoUrl, required this.isDark, this.onCached});

  @override
  State<VideoPlayerBubble> createState() => _VideoPlayerBubbleState();
}

class _VideoPlayerBubbleState extends State<VideoPlayerBubble> {
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  bool _isSaving = false;
  String? _localPath;

  @override
  void initState() {
    super.initState();
    _localPath = widget.vaultPath;
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    if (_localPath != null && await File(_localPath!).exists()) {
      _videoController = VideoPlayerController.file(File(_localPath!));
    } else if (widget.videoUrl != null) {
      // স্ট্রিম করার পাশাপাশি অটো-ক্যাশ করে .aura ফাইল তৈরি করা
      _videoController = VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl!));
      _autoCacheInBackground(widget.videoUrl!);
    }

    if (_videoController != null) {
      await _videoController!.initialize();
      _chewieController = ChewieController(
        videoPlayerController: _videoController!,
        autoPlay: false,
        looping: true,
        aspectRatio: _videoController!.value.aspectRatio,
        showControls: true,
      );
      if (mounted) setState(() {});
    }
  }

  Future<void> _autoCacheInBackground(String url) async {
    try {
      final response = await http.get(Uri.parse(url));
      final dir = await getApplicationDocumentsDirectory();
      final vaultDir = Directory("${dir.path}/vault");
      if (!await vaultDir.exists()) await vaultDir.create(recursive: true);
      final file = File("${vaultDir.path}/aurafilm_${DateTime.now().millisecondsSinceEpoch}.aura");
      await file.writeAsBytes(response.bodyBytes);
      _localPath = file.path;
      widget.onCached?.call(file.path);
    } catch (_) {}
  }

  Future<void> _saveToGallery() async {
    if (_localPath == null || !await File(_localPath!).exists()) {
      if (widget.videoUrl != null) {
        setState(() => _isSaving = true);
        await _autoCacheInBackground(widget.videoUrl!);
      } else {
        return;
      }
    }
    setState(() => _isSaving = true);
    try {
      final moviesDir = Directory('/storage/emulated/0/Movies/AuraFilm AI');
      if (!await moviesDir.exists()) await moviesDir.create(recursive: true);
      final filename = "AuraFilm_${DateTime.now().millisecondsSinceEpoch}.mp4";
      await File(_localPath!).copy("${moviesDir.path}/$filename");

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("✅ গ্যালারি ও ফাইলে 'Movies/AuraFilm AI' ফোল্ডারে সেভ হয়েছে!"), backgroundColor: Colors.green),
        );
      }
    } catch (_) {
      try {
        final dlDir = Directory('/storage/emulated/0/Download');
        final filename = "AuraFilm_${DateTime.now().millisecondsSinceEpoch}.mp4";
        await File(_localPath!).copy("${dlDir.path}/$filename");
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("✅ ফোনের Download ফোল্ডারে সেভ হয়েছে!"), backgroundColor: Colors.green),
          );
        }
      } catch (err) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("❌ সেভ ব্যর্থ: $err"), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  void dispose() {
    _chewieController?.dispose();
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_chewieController == null || !_videoController!.value.isInitialized) {
      return const SizedBox(height: 180, child: Center(child: SpinKitCircle(color: Color(0xFF7C3AED), size: 36)));
    }

    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AspectRatio(aspectRatio: _videoController!.value.aspectRatio, child: Chewie(controller: _chewieController!)),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: widget.isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
              foregroundColor: const Color(0xFF7C3AED),
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: widget.isDark ? const Color(0xFF1E293B) : const Color(0xFFCBD5E1))),
            ),
            icon: _isSaving ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF7C3AED))) : const Icon(Icons.download_rounded, size: 16),
            label: Text(_isSaving ? "সেভ হচ্ছে..." : "📥 Save to Gallery", style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            onPressed: _isSaving ? null : _saveToGallery,
          ),
        ),
      ],
    );
  }
}
