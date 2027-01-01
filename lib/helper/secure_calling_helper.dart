import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:stackfood_multivendor/common/widgets/custom_button_widget.dart';
import 'package:stackfood_multivendor/common/widgets/custom_snackbar_widget.dart';
import 'package:stackfood_multivendor/features/auth/controllers/auth_controller.dart';
import 'package:stackfood_multivendor/features/call/screens/online_call_screen.dart';
import 'package:stackfood_multivendor/util/app_constants.dart';
import 'package:stackfood_multivendor/util/dimensions.dart';
import 'package:stackfood_multivendor/util/styles.dart';

class SecureCallingHelper {
  /// Base URL of the deployed biteboxx-calling-service microservice
  static String get callingServiceUrl {
    final envUrl = dotenv.env['CALLING_SERVICE_URL'];
    if (envUrl != null && envUrl.isNotEmpty) {
      return envUrl;
    }
    return 'https://biteboxx-calling-service.onrender.com';
  }

  /// Masks a phone number so user privacy is maintained on screen.
  /// Example: "+919876543210" -> "+91 987•• ••210"
  static String maskPhoneNumber(String? phone) {
    if (phone == null || phone.trim().isEmpty) {
      return 'Protected Contact';
    }
    final clean = phone.trim();
    if (clean.length <= 4) {
      return '•••• ${clean.substring(clean.length > 2 ? clean.length - 2 : 0)}';
    }
    final visibleStart = clean.length > 6 ? clean.substring(0, 3) : '';
    final visibleEnd = clean.substring(clean.length - 3);
    return '$visibleStart •••• •••$visibleEnd (Protected)';
  }

  /// Initiates a call (currently using standard mobile phone dialer).
  /// Internet / WebRTC calling bottom sheet is commented out for now.
  static Future<void> initiateMaskedCall({
    required BuildContext context,
    required String orderId,
    required String? customerPhone,
    required String? targetPhone,
    required String targetName,
    String callerRole = 'customer',
  }) async {
    final cleanPhone = (targetPhone ?? '').trim();
    if (cleanPhone.isEmpty) {
      showCustomSnackBar('cannot_make_call'.tr);
      return;
    }

    final String telUrl = 'tel:$cleanPhone';
    if (await canLaunchUrlString(telUrl)) {
      await launchUrlString(telUrl, mode: LaunchMode.externalApplication);
    } else {
      showCustomSnackBar('cannot_make_call'.tr);
    }

    // Internet / online calling (WebRTC) disabled for now:
    // showModalBottomSheet(
    //   context: context,
    //   isScrollControlled: true,
    //   backgroundColor: Colors.transparent,
    //   builder: (ctx) => _MaskedCallBottomSheet(
    //     orderId: orderId,
    //     customerPhone: customerPhone,
    //     targetPhone: targetPhone,
    //     targetName: targetName,
    //     callerRole: callerRole,
    //   ),
    // );
  }
}

class _MaskedCallBottomSheet extends StatefulWidget {
  final String orderId;
  final String? customerPhone;
  final String? targetPhone;
  final String targetName;
  final String callerRole;

  const _MaskedCallBottomSheet({
    required this.orderId,
    required this.customerPhone,
    required this.targetPhone,
    required this.targetName,
    required this.callerRole,
  });

  @override
  State<_MaskedCallBottomSheet> createState() => _MaskedCallBottomSheetState();
}

class _MaskedCallBottomSheetState extends State<_MaskedCallBottomSheet> {
  bool _isStarting = false;

  String _resolveTargetRole() {
    final lower = widget.targetName.toLowerCase();
    if (lower.contains('restaurant') || lower.contains('kitchen') || lower.contains('hotel')) {
      return 'restaurant';
    }
    return 'delivery_man';
  }

  Future<void> _startOnlineCall() async {
    if (_isStarting) return;
    setState(() => _isStarting = true);

    try {
      final micStatus = await Permission.microphone.request();
      if (!micStatus.isGranted) {
        if (mounted) {
          setState(() => _isStarting = false);
          showCustomSnackBar('Microphone permission is required for online calling');
        }
        return;
      }

      // Best-effort push notification to ring the target party
      try {
        final String token = Get.isRegistered<AuthController>()
            ? Get.find<AuthController>().getUserToken()
            : '';
        final headers = <String, String>{
          'Content-Type': 'application/json',
          if (token.isNotEmpty) 'Authorization': 'Bearer $token',
        };
        await http
            .post(
              Uri.parse('${AppConstants.baseUrl}/api/v1/call/notify'),
              headers: headers,
              body: jsonEncode({
                'order_id': widget.orderId,
                'room_id': widget.orderId,
                'caller_role': widget.callerRole,
                'target_role': _resolveTargetRole(),
                'target_name': widget.targetName,
              }),
            )
            .timeout(const Duration(seconds: 5));
      } catch (e) {
        if (kDebugMode) {
          print('[SecureCallingHelper] Call notify best-effort error: $e');
        }
      }

      if (!mounted) return;
      Navigator.of(context).pop();
      Get.to(
        () => OnlineCallScreen(
          orderId: widget.orderId,
          targetName: widget.targetName,
          callerRole: widget.callerRole,
        ),
      );
    } catch (e) {
      if (kDebugMode) {
        print('[SecureCallingHelper] Start online call error: $e');
      }
      if (mounted) {
        setState(() => _isStarting = false);
        showCustomSnackBar('cannot_make_call'.tr);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(Dimensions.radiusExtraLarge)),
      ),
      padding: const EdgeInsets.all(Dimensions.paddingSizeLarge),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag handle
            Container(
              height: 4,
              width: 40,
              margin: const EdgeInsets.only(bottom: Dimensions.paddingSizeDefault),
              decoration: BoxDecoration(
                color: Theme.of(context).disabledColor.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),

            // Security Shield Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.shield_outlined, color: Colors.green, size: 28),
                ),
                const SizedBox(width: Dimensions.paddingSizeSmall),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Secure Masked Calling',
                        style: robotoBold.copyWith(fontSize: Dimensions.fontSizeLarge),
                      ),
                      Text(
                        'Identity & Number Protected',
                        style: robotoRegular.copyWith(
                          fontSize: Dimensions.fontSizeSmall,
                          color: Colors.green.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const Divider(height: 24),

            // Privacy Assurance Notice
            Container(
              padding: const EdgeInsets.all(Dimensions.paddingSizeSmall),
              decoration: BoxDecoration(
                color: Theme.of(context).primaryColor.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(Dimensions.radiusDefault),
                border: Border.all(color: Theme.of(context).primaryColor.withValues(alpha: 0.2)),
              ),
              child: Row(
                children: [
                  Icon(Icons.lock_outline, color: Theme.of(context).primaryColor, size: 20),
                  const SizedBox(width: Dimensions.paddingSizeSmall),
                  Expanded(
                    child: Text(
                      'Your phone number remains hidden. Both parties are connected via a protected Biteboxx virtual number.',
                      style: robotoRegular.copyWith(fontSize: Dimensions.fontSizeSmall),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Dimensions.paddingSizeLarge),

            // Recipient Details
            Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: Theme.of(context).disabledColor.withValues(alpha: 0.1),
                  child: Icon(Icons.person, color: Theme.of(context).primaryColor),
                ),
                const SizedBox(width: Dimensions.paddingSizeSmall),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.targetName,
                        style: robotoMedium.copyWith(fontSize: Dimensions.fontSizeDefault),
                      ),
                      Text(
                        'Order #${widget.orderId} • ${SecureCallingHelper.maskPhoneNumber(widget.targetPhone)}',
                        style: robotoRegular.copyWith(
                          fontSize: Dimensions.fontSizeSmall,
                          color: Theme.of(context).disabledColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Dimensions.paddingSizeExtraLarge),

            // Action Button
            if (_isStarting)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: Dimensions.paddingSizeDefault),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                    SizedBox(width: 12),
                    Text('Connecting online audio call...'),
                  ],
                ),
              )
            else
              CustomButtonWidget(
                buttonText: 'Start Online Audio Call',
                icon: Icons.phone_in_talk,
                onPressed: _startOnlineCall,
              ),

            const SizedBox(height: Dimensions.paddingSizeSmall),
            Text(
              'End-to-End Privacy Guaranteed by Biteboxx',
              style: robotoRegular.copyWith(
                fontSize: Dimensions.fontSizeExtraSmall,
                color: Theme.of(context).disabledColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
