import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:external_app_launcher/external_app_launcher.dart';
import 'package:image_picker/image_picker.dart';

class GeminiService {
  late final GenerativeModel _model;
  late final ChatSession _chat;
  final ImagePicker _picker = ImagePicker();

  GeminiService() {
    final apiKey = dotenv.env['GEMINI_API_KEY'];
    if (apiKey == null) {
      throw Exception('No GEMINI_API_KEY found in .env');
    }

    final tools = [
      Tool(
        functionDeclarations: [
          FunctionDeclaration(
            'openGmail',
            'Opens the Gmail app or website to compose an email.',
            Schema(
              SchemaType.object,
              properties: {
                'recipient': Schema(
                  SchemaType.string,
                  description: 'The email address of the recipient (optional).',
                ),
                'subject': Schema(
                  SchemaType.string,
                  description: 'The subject of the email (optional).',
                ),
                'body': Schema(
                  SchemaType.string,
                  description: 'The body of the email (optional).',
                ),
              },
            ),
          ),
          FunctionDeclaration(
            'openFacebook',
            'Opens the Facebook app or website.',
            Schema(SchemaType.object, properties: {}),
          ),
          FunctionDeclaration(
            'openCamera',
            'Opens the camera to take a picture.',
            Schema(SchemaType.object, properties: {}),
          ),
          FunctionDeclaration(
            'openApp',
            'Opens an app on the device given its package name.',
            Schema(
              SchemaType.object,
              properties: {
                'packageName': Schema(
                  SchemaType.string,
                  description:
                      'The package name of the app (e.g., com.whatsapp).',
                ),
              },
              requiredProperties: ['packageName'],
            ),
          ),
        ],
      ),
    ];

    _model = GenerativeModel(
      model: 'gemini-2.5-flash',
      apiKey: apiKey,
      tools: tools,
    );

    _chat = _model.startChat();
  }

  Future<String> sendMessage(File audioFile) async {
    try {
      final audioBytes = await audioFile.readAsBytes();
      final content = Content.multi([
        DataPart('audio/mp4', audioBytes), // M4A is MP4 audio
        TextPart('Please listen to this audio and execute any requests.'),
      ]);

      var response = await _chat.sendMessage(content);
      debugPrint('Gemini Response: ${response.text}');
      debugPrint('Function Calls: ${response.functionCalls.length}');

      // Handle function calls loop
      while (response.functionCalls.isNotEmpty) {
        final functionCalls = response.functionCalls;
        final functionResponses = <FunctionResponse>[];

        for (var call in functionCalls) {
          debugPrint('Executing function: ${call.name}');
          final result = await _executeFunction(call);
          debugPrint('Function result: $result');
          functionResponses.add(FunctionResponse(call.name, result));
        }

        response = await _chat.sendMessage(
          Content.functionResponses(functionResponses),
        );
        debugPrint('Gemini Follow-up Response: ${response.text}');
      }

      return response.text ?? 'No response from AI.';
    } catch (e) {
      debugPrint('Gemini Error: $e');
      return 'Error: $e';
    }
  }

  Future<Map<String, Object?>> _executeFunction(FunctionCall call) async {
    switch (call.name) {
      case 'openGmail':
        return await _openGmail(call.args);
      case 'openFacebook':
        return await _openFacebook();
      case 'openCamera':
        return await _openCamera();
      case 'openApp':
        return await _openApp(call.args);
      default:
        return {'error': 'Function not found'};
    }
  }

  Future<Map<String, Object?>> _openGmail(Map<String, Object?> args) async {
    final recipient = args['recipient'] as String? ?? '';
    final subject = args['subject'] as String? ?? '';
    final body = args['body'] as String? ?? '';

    final Uri emailLaunchUri = Uri(
      scheme: 'mailto',
      path: recipient,
      query: _encodeQueryParameters(<String, String>{
        if (subject.isNotEmpty) 'subject': subject,
        if (body.isNotEmpty) 'body': body,
      }),
    );

    if (await canLaunchUrl(emailLaunchUri)) {
      await launchUrl(emailLaunchUri);
      return {'result': 'Gmail opened'};
    } else {
      return {'error': 'Could not launch Gmail'};
    }
  }

  String? _encodeQueryParameters(Map<String, String> params) {
    return params.entries
        .map(
          (e) =>
              '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}',
        )
        .join('&');
  }

  Future<Map<String, Object?>> _openFacebook() async {
    final Uri fbUrl = Uri.parse('https://www.facebook.com');
    if (await canLaunchUrl(fbUrl)) {
      await launchUrl(fbUrl, mode: LaunchMode.externalApplication);
      return {'result': 'Facebook opened'};
    } else {
      return {'error': 'Could not launch Facebook'};
    }
  }

  Future<Map<String, Object?>> _openCamera() async {
    try {
      final XFile? photo = await _picker.pickImage(source: ImageSource.camera);
      if (photo != null) {
        return {'result': 'Photo taken: ${photo.path}'};
      } else {
        return {'result': 'Camera closed without taking photo'};
      }
    } catch (e) {
      return {'error': 'Failed to open camera: $e'};
    }
  }

  Future<Map<String, Object?>> _openApp(Map<String, Object?> args) async {
    final packageName = args['packageName'] as String?;
    if (packageName == null) {
      return {'error': 'Package name is required'};
    }

    try {
      final isInstalled = await LaunchApp.isAppInstalled(
        androidPackageName: packageName,
        iosUrlScheme: packageName, // simplistic mapping for iOS
      );

      if (isInstalled == true) {
        await LaunchApp.openApp(
          androidPackageName: packageName,
          iosUrlScheme: packageName,
        );
        return {'result': 'App $packageName opened'};
      } else {
        return {'error': 'App $packageName is not installed'};
      }
    } catch (e) {
      return {'error': 'Failed to open app: $e'};
    }
  }
}
