import 'dart:async';

import 'package:intl/intl.dart';
import 'package:stackfood_multivendor/common/widgets/rating_bar_widget.dart';
import 'package:stackfood_multivendor/features/auth/controllers/auth_controller.dart';
import 'package:stackfood_multivendor/features/order/controllers/order_controller.dart';
import 'package:stackfood_multivendor/features/order/domain/models/order_model.dart';
import 'package:stackfood_multivendor/features/splash/controllers/splash_controller.dart';
import 'package:stackfood_multivendor/util/dimensions.dart';
import 'package:stackfood_multivendor/util/images.dart';
import 'package:stackfood_multivendor/util/styles.dart';
import 'package:stackfood_multivendor/features/order/widgets/change_order_address_bottom_sheet.dart';
import 'package:stackfood_multivendor/features/order/widgets/address_details_widget.dart';
import 'package:stackfood_multivendor/common/widgets/custom_image_widget.dart';
import 'package:stackfood_multivendor/common/widgets/custom_snackbar_widget.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:stackfood_multivendor/helper/secure_calling_helper.dart';
import 'package:stackfood_multivendor/features/profile/controllers/profile_controller.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:get/get.dart';

class TrackDetailsView extends StatefulWidget {
  final OrderModel track;
  final Function callback;
  const TrackDetailsView({super.key, required this.track, required this.callback});

  @override
  State<TrackDetailsView> createState() => _TrackDetailsViewState();
}

class _TrackDetailsViewState extends State<TrackDetailsView> {
  Timer? _etaTimer;

  @override
  void initState() {
    super.initState();
    _etaTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _etaTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final OrderModel track = widget.track;
    double distance = 0;
    bool takeAway = track.orderType == 'take_away';
    if(track.deliveryMan != null) {
      distance = Geolocator.distanceBetween(
        double.parse(track.deliveryAddress!.latitude!), double.parse(track.deliveryAddress!.longitude!),
        double.parse(track.deliveryMan!.lat ?? '0'), double.parse(track.deliveryMan!.lng ?? '0'),
      ) / 1000;
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: Dimensions.paddingSizeLarge, horizontal: Dimensions.paddingSizeDefault),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Dimensions.radiusLarge),
        color: Theme.of(context).cardColor,
      ),
      alignment: Alignment.center,
      child: (!takeAway && track.deliveryMan == null) ? Padding(
        padding: const EdgeInsets.all(Dimensions.paddingSizeSmall),
        child: Column(children: [

          Text('order_status'.tr == 'order_status' ? 'Order Status' : 'order_status'.tr, style: robotoRegular.copyWith(color: Theme.of(context).disabledColor)),
          const SizedBox(height: Dimensions.paddingSizeExtraSmall),

          Center(
            child: Text(
              _getTrackStatusTitle(track.orderStatus, takeAway),
              style: robotoBold.copyWith(fontSize: Dimensions.fontSizeOverLarge, color: Theme.of(context).primaryColor),
              textAlign: TextAlign.center,
            ),
          ),

          _buildTrackingHighlights(context, track),

        ]),
      ) : Column(children: [

        Container(
          height: 5, width: 80,
          decoration: BoxDecoration(
            color: Theme.of(context).disabledColor,
            borderRadius: BorderRadius.circular(Dimensions.radiusSmall),
          ),
        ),
        const SizedBox(height: Dimensions.paddingSizeLarge),

        Text('order_status'.tr == 'order_status' ? 'Order Status' : 'order_status'.tr, style: robotoRegular.copyWith(color: Theme.of(context).disabledColor)),
        const SizedBox(height: Dimensions.paddingSizeExtraSmall),

        Center(
          child: Text(
            _getTrackStatusTitle(track.orderStatus, takeAway),
            style: robotoBold.copyWith(fontSize: Dimensions.fontSizeOverLarge, color: Theme.of(context).primaryColor),
            textAlign: TextAlign.center,
          ),
        ),

        _buildTrackingHighlights(context, track),

        Divider(color: Theme.of(context).disabledColor.withValues(alpha: 0.3), thickness: 1, height: 30),

        takeAway ? InkWell(
          onTap: () async {
            String url ='https://www.google.com/maps/dir/?api=1&destination=${track.restaurant != null ? track.restaurant!.latitude : '0'}'
                ',${track.restaurant != null ? track.restaurant!.longitude : '0'}&mode=d';
            if (await canLaunchUrlString(url)) {
              Get.find<OrderController>().cancelTimer();
              await launchUrlString(url, mode: LaunchMode.externalApplication);
              Get.find<OrderController>().callTrackOrderApi(orderModel: Get.find<OrderController>().trackModel!, orderId: track.id.toString());
            }else {
              showCustomSnackBar('unable_to_launch_google_map'.tr);
            }
          },
          child: Column(children: [
            Icon(Icons.directions, size: 25, color: Theme.of(context).primaryColor),
            Text(
              'direction'.tr,
              style: robotoRegular.copyWith(fontSize: Dimensions.fontSizeSmall, color: Theme.of(context).disabledColor),
            ),
            const SizedBox(height: Dimensions.paddingSizeSmall),
          ]),
        ) : Column(children: [
          Image.asset(Images.route, height: 20, width: 20, color: Theme.of(context).primaryColor),
          Text(
            '${distance.toStringAsFixed(2)} ${'km'.tr}',
            style: robotoRegular.copyWith(fontSize: Dimensions.fontSizeSmall, color: Theme.of(context).disabledColor),
          ),
          const SizedBox(height: Dimensions.paddingSizeSmall),
        ]),

        Row(children: [

          Container(
            padding: const EdgeInsets.all(Dimensions.paddingSizeExtraSmall),
            decoration: BoxDecoration(
              color: Theme.of(context).disabledColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: Dimensions.paddingSizeExtraSmall),

          Flexible(
            child: Text(
              takeAway ? track.deliveryAddress!.address! : track.deliveryMan!.location!,
              style: robotoMedium.copyWith(color: Theme.of(context).textTheme.bodyMedium!.color!.withValues(alpha: 0.7)),
              maxLines: 1, overflow: TextOverflow.ellipsis,
            ),
          ),

        ]),

        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.only(left: 3),
            color: Theme.of(context).disabledColor.withValues(alpha: 0.3),
            height: 20, width: 3,
          ),
        ),

        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [

          Container(
            padding: const EdgeInsets.all(Dimensions.paddingSizeExtraSmall),
            decoration: BoxDecoration(
              color: Theme.of(context).primaryColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: Dimensions.paddingSizeExtraSmall),

          Flexible(
            child: takeAway ? Text(track.restaurant != null ? track.restaurant!.address! : '',
              style: robotoMedium.copyWith(color: Theme.of(context).textTheme.bodyMedium!.color!.withValues(alpha: 0.7)),
              maxLines: 2, overflow: TextOverflow.ellipsis,
            ) : AddressDetailsWidget(addressDetails: track.deliveryAddress),
          ),

        ]),
        if (!takeAway && ['pending', 'confirmed', 'processing', 'handover', 'picked_up'].contains(track.orderStatus)) ...[
          const SizedBox(height: Dimensions.paddingSizeExtraSmall),
          Align(
            alignment: Alignment.centerRight,
            child: InkWell(
              onTap: () {
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (context) => ChangeOrderAddressBottomSheet(order: track),
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Theme.of(context).primaryColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(Dimensions.radiusSmall),
                  border: Border.all(color: Theme.of(context).primaryColor.withValues(alpha: 0.5)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.edit_location_alt, size: 14, color: Theme.of(context).primaryColor),
                    const SizedBox(width: 4),
                    Text(
                      'Change Address',
                      style: robotoMedium.copyWith(fontSize: Dimensions.fontSizeExtraSmall, color: Theme.of(context).primaryColor),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: Dimensions.paddingSizeSmall),

        Container(
          width: context.width,
          padding: const EdgeInsets.all(Dimensions.paddingSizeDefault),
          decoration: BoxDecoration(
            color: Theme.of(context).primaryColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(Dimensions.radiusLarge),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

            Text(
              takeAway ? 'restaurant_details'.tr : 'delivery_man_details'.tr,
              style: robotoBold.copyWith(color: Theme.of(context).disabledColor),
            ),
            const SizedBox(height: Dimensions.paddingSizeSmall),

            Row(children: [

              ClipOval(child: CustomImageWidget(
                image: '${takeAway ? track.restaurant != null ? track.restaurant!.logoFullUrl : '' : track.deliveryMan!.imageFullUrl}',
                height: 45, width: 45, fit: BoxFit.cover,
              )),
              const SizedBox(width: Dimensions.paddingSizeSmall),

              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  takeAway ? track.restaurant != null ? track.restaurant!.name! : 'no_restaurant_data_found'.tr : '${track.deliveryMan!.fName} ${track.deliveryMan!.lName}',
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: robotoBold.copyWith(fontSize: Dimensions.fontSizeSmall),
                ),

                RatingBarWidget(
                  rating: takeAway ? track.restaurant != null ? track.restaurant!.avgRating : 0 : track.deliveryMan!.avgRating, size: 15,
                  ratingCount: takeAway ? track.restaurant != null ? track.restaurant!.ratingCount : 0 : track.deliveryMan!.ratingCount,
                ),
              ])),

              Get.find<AuthController>().isLoggedIn() ? InkWell(
                onTap: widget.callback as void Function()?,
                child: Image.asset(Images.chatImageOrderDetails, height: 25, width: 25),
              ) : const SizedBox(),
              const SizedBox(width: Dimensions.paddingSizeLarge),

              InkWell(
                onTap: () {
                  final customerPhone = track.deliveryAddress?.contactPersonNumber ??
                      (Get.isRegistered<ProfileController>() ? Get.find<ProfileController>().userInfoModel?.phone : null);
                  final targetPhone = takeAway
                      ? (track.restaurant != null ? track.restaurant!.phone : '')
                      : (track.deliveryMan != null ? track.deliveryMan!.phone : '');
                  final targetName = takeAway
                      ? (track.restaurant != null ? track.restaurant!.name ?? 'Restaurant' : 'Restaurant')
                      : (track.deliveryMan != null ? '${track.deliveryMan!.fName ?? ''} ${track.deliveryMan!.lName ?? ''}'.trim() : 'Delivery Partner');

                  SecureCallingHelper.initiateMaskedCall(
                    context: context,
                    orderId: track.id.toString(),
                    customerPhone: customerPhone,
                    targetPhone: targetPhone,
                    targetName: targetName.isNotEmpty ? targetName : 'Delivery Partner',
                    callerRole: 'customer',
                  );
                },
                child: Image.asset(Images.callImageOrderDetails, height: 25, width: 25),
              ),

            ]),

          ]),
        ),

      ]),
    );
  }

  String _getTrackStatusTitle(String? status, bool takeAway) {
    if (status == 'pending') {
      return 'Order Placed';
    } else if (status == 'accepted' || status == 'confirmed') {
      return 'Confirmed';
    } else if (status == 'processing') {
      return 'Cooking';
    } else if (status == 'handover') {
      return takeAway ? 'Ready for Pickup' : 'Food Ready';
    } else if (status == 'picked_up') {
      return 'Out for Delivery';
    } else if (status == 'delivered') {
      return 'Delivered';
    } else if (status == 'canceled') {
      return 'Canceled';
    }
    return (status ?? '').replaceAll('_', ' ').capitalizeFirst ?? '';
  }

  Widget _buildTrackingHighlights(BuildContext context, OrderModel track) {
    final bool isTerminal = ['delivered', 'canceled', 'failed', 'refunded'].contains(track.orderStatus);
    final bool showArrivalBanner = track.riderArrivedAt != null &&
        track.riderArrivedAt!.isNotEmpty &&
        track.orderStatus == 'picked_up';
    final bool showOtp = (Get.find<SplashController>().configModel?.orderDeliveryVerification == true) &&
        !(track.isContactless ?? false) &&
        !isTerminal &&
        track.otp != null &&
        track.otp!.isNotEmpty;
    final bool showContactless = track.isContactless == true;

    DateTime? eta = _computeEta(track);
    final int? remainingMinutes = eta != null ? (eta.difference(DateTime.now()).inSeconds / 60).ceil() : null;
    final int prepExtended = track.prepExtendedMinutes ?? 0;

    if (!showArrivalBanner && isTerminal && !showContactless) {
      return const SizedBox.shrink();
    }

    return Column(
      children: [
        if (showArrivalBanner) ...[
          const SizedBox(height: Dimensions.paddingSizeSmall),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: Dimensions.paddingSizeDefault, vertical: Dimensions.paddingSizeSmall),
            decoration: BoxDecoration(
              color: Colors.green.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(Dimensions.radiusDefault),
              border: Border.all(color: Colors.green.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                const Icon(Icons.notifications_active_rounded, color: Colors.green, size: 20),
                const SizedBox(width: Dimensions.paddingSizeSmall),
                Expanded(
                  child: Text(
                    'Your delivery partner has arrived!',
                    style: robotoBold.copyWith(color: Colors.green.shade800, fontSize: Dimensions.fontSizeDefault),
                  ),
                ),
              ],
            ),
          ),
        ],

        if (!isTerminal && remainingMinutes != null) ...[
          const SizedBox(height: Dimensions.paddingSizeSmall),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Dimensions.paddingSizeSmall,
            runSpacing: Dimensions.paddingSizeExtraSmall,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: Dimensions.paddingSizeDefault, vertical: 6),
                decoration: BoxDecoration(
                  color: (remainingMinutes < 0 ? Colors.orange : Theme.of(context).primaryColor).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(Dimensions.radiusLarge),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.timer_outlined,
                      size: 16,
                      color: remainingMinutes < 0 ? Colors.orange.shade800 : Theme.of(context).primaryColor,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      remainingMinutes > 0
                          ? 'Arriving in $remainingMinutes min'
                          : (remainingMinutes == 0
                              ? 'Arriving any moment'
                              : 'Delayed by ${remainingMinutes.abs()} min'),
                      style: robotoMedium.copyWith(
                        fontSize: Dimensions.fontSizeSmall,
                        color: remainingMinutes < 0 ? Colors.orange.shade800 : Theme.of(context).primaryColor,
                      ),
                    ),
                  ],
                ),
              ),
              if (prepExtended > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: Dimensions.paddingSizeSmall, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(Dimensions.radiusLarge),
                  ),
                  child: Text(
                    '+$prepExtended min prep time',
                    style: robotoMedium.copyWith(fontSize: Dimensions.fontSizeExtraSmall, color: Colors.amber.shade900),
                  ),
                ),
            ],
          ),
        ],

        if (showOtp) ...[
          const SizedBox(height: Dimensions.paddingSizeSmall),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: Dimensions.paddingSizeDefault, vertical: Dimensions.paddingSizeSmall),
            decoration: BoxDecoration(
              color: Theme.of(context).primaryColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(Dimensions.radiusDefault),
              border: Border.all(color: Theme.of(context).primaryColor.withValues(alpha: 0.25)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(Icons.lock_outline_rounded, size: 18, color: Theme.of(context).primaryColor),
                    const SizedBox(width: Dimensions.paddingSizeExtraSmall),
                    Text(
                      'Handover OTP',
                      style: robotoMedium.copyWith(fontSize: Dimensions.fontSizeSmall),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: Dimensions.paddingSizeSmall, vertical: 4),
                  decoration: BoxDecoration(
                    color: Theme.of(context).primaryColor,
                    borderRadius: BorderRadius.circular(Dimensions.radiusSmall),
                  ),
                  child: Text(
                    track.otp!,
                    style: robotoBold.copyWith(
                      fontSize: Dimensions.fontSizeDefault,
                      color: Colors.white,
                      letterSpacing: 3,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        if (showContactless) ...[
          const SizedBox(height: Dimensions.paddingSizeSmall),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: Dimensions.paddingSizeDefault, vertical: Dimensions.paddingSizeSmall),
            decoration: BoxDecoration(
              color: Colors.blue.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(Dimensions.radiusDefault),
              border: Border.all(color: Colors.blue.withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                Icon(Icons.door_front_door_outlined, size: 18, color: Colors.blue.shade700),
                const SizedBox(width: Dimensions.paddingSizeSmall),
                Expanded(
                  child: Text(
                    'Contactless Delivery: Rider will leave at your door & upload a photo',
                    style: robotoMedium.copyWith(fontSize: Dimensions.fontSizeExtraSmall, color: Colors.blue.shade800),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  DateTime? _computeEta(OrderModel track) {
    final DateTime? explicitEta = _parseDateTime(track.estimatedDeliveryAt);
    if (explicitEta != null) {
      return explicitEta;
    }
    final DateTime? created = _parseDateTime(track.createdAt);
    if (created == null) {
      return null;
    }
    int minutes = (track.processingTime != null && track.processingTime! > 0)
        ? track.processingTime!
        : _parseDeliveryMinutes(track.restaurant?.deliveryTime);
    if ((track.prepExtendedMinutes ?? 0) > 0) {
      minutes += track.prepExtendedMinutes!;
    }
    return created.add(Duration(minutes: minutes));
  }

  int _parseDeliveryMinutes(String? deliveryTime) {
    if (deliveryTime == null || deliveryTime.trim().isEmpty) return 30;
    final matches = RegExp(r'\d+').allMatches(deliveryTime).map((m) => int.tryParse(m.group(0)!)).whereType<int>().toList();
    if (matches.isEmpty) return 30;
    return matches.last;
  }

  DateTime? _parseDateTime(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final parsed = DateTime.tryParse(raw.trim());
      if (parsed != null) {
        return raw.contains('Z') || raw.contains('+') ? parsed.toLocal() : parsed;
      }
      return DateFormat('yyyy-MM-dd HH:mm:ss').tryParse(raw.trim());
    } catch (_) {
      return null;
    }
  }
}
