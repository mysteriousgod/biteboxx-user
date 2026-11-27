import 'package:stackfood_multivendor/features/auth/widgets/auth_dialog_widget.dart';
import 'package:stackfood_multivendor/features/checkout/controllers/checkout_controller.dart';
import 'package:stackfood_multivendor/features/checkout/widgets/coupon_section.dart';
import 'package:stackfood_multivendor/features/checkout/widgets/delivery_man_tips_section.dart';
import 'package:stackfood_multivendor/features/checkout/widgets/delivery_option_button.dart';
import 'package:stackfood_multivendor/features/checkout/widgets/delivery_section.dart';
import 'package:stackfood_multivendor/features/checkout/widgets/estimated_arrival_time_widget.dart';
import 'package:stackfood_multivendor/features/checkout/widgets/guest_login_widget.dart';
import 'package:stackfood_multivendor/features/checkout/widgets/order_type_widget.dart';
import 'package:stackfood_multivendor/features/checkout/widgets/payment_section.dart';
import 'package:stackfood_multivendor/features/checkout/widgets/subscription_view.dart';
import 'package:stackfood_multivendor/features/checkout/widgets/time_slot_section.dart';
import 'package:stackfood_multivendor/features/splash/controllers/splash_controller.dart';
import 'package:stackfood_multivendor/features/auth/controllers/auth_controller.dart';
import 'package:stackfood_multivendor/features/location/controllers/location_controller.dart';
import 'package:stackfood_multivendor/helper/auth_helper.dart';
import 'package:stackfood_multivendor/helper/responsive_helper.dart';
import 'package:stackfood_multivendor/helper/route_helper.dart';
import 'package:stackfood_multivendor/util/dimensions.dart';
import 'package:stackfood_multivendor/util/images.dart';
import 'package:stackfood_multivendor/util/styles.dart';
import 'package:stackfood_multivendor/common/widgets/custom_snackbar_widget.dart';
import 'package:stackfood_multivendor/common/widgets/custom_text_field_widget.dart';
import 'package:stackfood_multivendor/features/cart/controllers/cart_controller.dart';
import 'package:stackfood_multivendor/util/app_constants.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:just_the_tooltip/just_the_tooltip.dart';

class TopSectionWidget extends StatelessWidget {
  final double charge;
  final double deliveryCharge;
  final LocationController locationController;
  final bool tomorrowClosed;
  final bool todayClosed;
  final double price;
  final double discount;
  final double addOns;
  final bool restaurantSubscriptionActive;
  final bool showTips;
  final bool isCashOnDeliveryActive;
  final bool isDigitalPaymentActive;
  final bool isOfflinePaymentActive;
  final bool isWalletActive;
  final bool fromCart;
  final double total;
  final JustTheController tooltipController3;
  final JustTheController tooltipController2;
  final TextEditingController guestNameTextEditingController;
  final TextEditingController guestNumberTextEditingController;
  final TextEditingController guestEmailController;
  final FocusNode guestNumberNode;
  final FocusNode guestEmailNode;
  final JustTheController loginTooltipController;
  final Function() callBack;
  final String deliveryChargeForView;
  final JustTheController deliveryFeeTooltipController;
  final double badWeatherCharge;
  final double extraChargeForToolTip;
  final ScrollController deliveryOptionScrollController;

  const TopSectionWidget({
    super.key, required this.charge, required this.deliveryCharge, required this.locationController,
    required this.tomorrowClosed, required this.todayClosed, required this.price, required this.discount,
    required this.addOns, required this.restaurantSubscriptionActive, required this.showTips,
    required this.isCashOnDeliveryActive, required this.isDigitalPaymentActive, required this.isWalletActive,
    required this.fromCart, required this.total, required this.tooltipController3, required this.tooltipController2,
    required this.guestNameTextEditingController, required this.guestNumberTextEditingController, required this.guestNumberNode,
    required this.isOfflinePaymentActive, required this.guestEmailController, required this.guestEmailNode,
    required this.loginTooltipController, required this.callBack, required this.deliveryChargeForView,
    required this.deliveryFeeTooltipController, required this.badWeatherCharge, required this.extraChargeForToolTip, required this.deliveryOptionScrollController});

  @override
  Widget build(BuildContext context) {
    bool takeAway = false;
    bool isDesktop = ResponsiveHelper.isDesktop(context);
    bool isGuestLoggedIn = Get.find<AuthController>().isGuestLoggedIn();
    bool isLoggedIn = Get.find<AuthController>().isLoggedIn();

    return GetBuilder<CheckoutController>(builder: (checkoutController) {
      takeAway = (checkoutController.orderType == 'take_away');
      return Column(children: [

        SizedBox(height: isGuestLoggedIn && !isDesktop ? Dimensions.paddingSizeSmall : 0),

        isGuestLoggedIn ? GuestLoginWidget(
          loginTooltipController: loginTooltipController,
          onTap: () async {
            if(!isDesktop) {
              await Get.toNamed(RouteHelper.getSignInRoute(Get.currentRoute))!.then((value) {
                if(AuthHelper.isLoggedIn()) {
                  callBack();
                }
              });
            }else{
              Get.dialog(const Center(child: AuthDialogWidget(exitFromApp: false, backFromThis: true))).then((value) {
                if(AuthHelper.isLoggedIn()) {
                  callBack();
                }
              });
            }
          },
        ) : const SizedBox(),
        SizedBox(height: isGuestLoggedIn ? Dimensions.paddingSizeSmall : 0),

        Builder(
          builder: (context) {
            bool hasSubscriptionOnlyItem = Get.isRegistered<CartController>() &&
                Get.find<CartController>().cartList.any((cart) => cart.product?.isSubscriptionOnly == true);
            bool isSubscriptionAvailable = AppConstants.enableSubscriptionFeature && (restaurantSubscriptionActive || hasSubscriptionOnlyItem);

            if (!isSubscriptionAvailable || !isLoggedIn || (!isCashOnDeliveryActive && !isDigitalPaymentActive)) {
              return const SizedBox();
            }

            if (hasSubscriptionOnlyItem && !checkoutController.subscriptionOrder) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                checkoutController.setSubscription(true);
              });
            }

            return Column(
              children: [
                SizedBox(height: !isDesktop ? Dimensions.paddingSizeSmall : 0),
                Container(
                  width: context.width,
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(Dimensions.radiusDefault),
                    boxShadow: [BoxShadow(color: Colors.grey.withValues(alpha: 0.1), spreadRadius: 1, blurRadius: 10, offset: const Offset(0, 1))],
                  ),
                  margin: EdgeInsets.symmetric(horizontal: isDesktop ? 0 : Dimensions.fontSizeDefault),
                  padding: EdgeInsets.symmetric(vertical: Dimensions.paddingSizeSmall, horizontal: isDesktop ? Dimensions.paddingSizeLarge : Dimensions.paddingSizeLarge),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('order_type'.tr, style: robotoMedium),
                    if (hasSubscriptionOnlyItem) ...[
                      const SizedBox(height: Dimensions.paddingSizeExtraSmall),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: Dimensions.paddingSizeDefault, vertical: Dimensions.paddingSizeSmall),
                        decoration: BoxDecoration(
                          color: Theme.of(context).primaryColor.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(Dimensions.radiusSmall),
                          border: Border.all(color: Theme.of(context).primaryColor.withValues(alpha: 0.25)),
                        ),
                        child: Row(children: [
                          Icon(Icons.auto_awesome, color: Theme.of(context).primaryColor, size: 20),
                          const SizedBox(width: Dimensions.paddingSizeSmall),
                          Expanded(
                            child: Text(
                              'cart_has_subscription_only_item_note'.tr,
                              style: robotoRegular.copyWith(fontSize: Dimensions.fontSizeSmall, color: Theme.of(context).primaryColor),
                            ),
                          ),
                        ]),
                      ),
                    ],
                    const SizedBox(height: Dimensions.paddingSizeSmall),
                    Row(children: [
                      Expanded(child: OrderTypeWidget(
                        title: 'regular'.tr,
                        icon: Images.regularOrder,
                        isSelected: !checkoutController.subscriptionOrder,
                        onTap: () {
                          if (hasSubscriptionOnlyItem) {
                            showCustomSnackBar('this_cart_contains_subscription_only_items'.tr);
                            return;
                          }
                          checkoutController.setSubscription(false);
                          if(checkoutController.isPartialPay){
                            checkoutController.changePartialPayment();
                          } else {
                            checkoutController.setPaymentMethod(-1);
                          }
                          checkoutController.updateTips(
                            checkoutController.getDmTipIndex().isNotEmpty ? int.parse(checkoutController.getDmTipIndex()) : 1, notify: false,
                          );
                        },
                      )),
                      SizedBox(width: (isCashOnDeliveryActive || isDigitalPaymentActive) ? Dimensions.paddingSizeSmall : 0),

                      Expanded(child: OrderTypeWidget(
                        title: 'subscription'.tr,
                        icon: Images.subscriptionOrder,
                        isSelected: checkoutController.subscriptionOrder,
                        onTap: () {
                          checkoutController.setSubscription(true);
                          checkoutController.addTips(0);
                          if(checkoutController.isPartialPay){
                            checkoutController.changePartialPayment();
                          } else {
                            checkoutController.setPaymentMethod(-1);
                          }
                        },
                      )),
                    ]),
                    const SizedBox(height: Dimensions.paddingSizeLarge),

                    checkoutController.subscriptionOrder ? SubscriptionView(
                      checkoutController: checkoutController,
                    ) : const SizedBox(),
                    SizedBox(height: checkoutController.subscriptionOrder ? Dimensions.paddingSizeLarge : 0),
                  ]),
                ),
                SizedBox(height: ResponsiveHelper.isMobile(context) ? Dimensions.paddingSizeSmall : 0),
              ],
            );
          }
        ),

        checkoutController.restaurant != null ? Container(
          width: context.width,
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(Dimensions.radiusDefault),
            boxShadow: [BoxShadow(color: Colors.grey.withValues(alpha: 0.1), spreadRadius: 1, blurRadius: 10, offset: const Offset(0, 1))],
          ),
          margin: EdgeInsets.symmetric(horizontal: isDesktop ? 0 : Dimensions.fontSizeDefault),
          padding: EdgeInsets.symmetric(horizontal: isDesktop ? Dimensions.paddingSizeLarge : Dimensions.paddingSizeSmall, vertical: Dimensions.paddingSizeSmall),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

            Text('delivery_option'.tr, style: robotoMedium),
            const SizedBox(height: Dimensions.paddingSizeDefault),

            SingleChildScrollView(controller: deliveryOptionScrollController, scrollDirection: Axis.horizontal, child: Row(children: [

              (Get.find<SplashController>().configModel!.homeDelivery! && checkoutController.restaurant!.delivery!) ? DeliveryOptionButton(
                value: 'delivery', title: 'home_delivery'.tr, charge: charge,
                isFree: checkoutController.restaurant!.freeDelivery, total: total,
                chargeForView: deliveryChargeForView, deliveryFeeTooltipController: deliveryFeeTooltipController,
                badWeatherCharge: badWeatherCharge, extraChargeForToolTip: extraChargeForToolTip,
              ) : const SizedBox(),
              SizedBox(width: (Get.find<SplashController>().configModel!.homeDelivery! && checkoutController.restaurant!.delivery!) ? Dimensions.paddingSizeDefault : 0),

              (Get.find<SplashController>().configModel!.takeAway! && checkoutController.restaurant!.takeAway!) ? DeliveryOptionButton(
                value: 'take_away', title: 'take_away'.tr, charge: deliveryCharge, isFree: true, total: total,
                badWeatherCharge: badWeatherCharge, extraChargeForToolTip: extraChargeForToolTip,
              ) : const SizedBox(),
              SizedBox(width: (Get.find<SplashController>().configModel!.takeAway! && checkoutController.restaurant!.takeAway!) ? Dimensions.paddingSizeDefault : 0),

              (Get.find<SplashController>().configModel!.dineInOrderOption! && checkoutController.restaurant!.isActiveDineIn!) ? DeliveryOptionButton(
                value: 'dine_in', title: 'dine_in'.tr, charge: deliveryCharge, isFree: true, total: total,
                badWeatherCharge: badWeatherCharge, extraChargeForToolTip: extraChargeForToolTip, guestNameTextEditingController: guestNameTextEditingController,
                guestNumberTextEditingController: guestNumberTextEditingController, guestEmailController: guestEmailController,
              ) : const SizedBox(),

            ])),
            SizedBox(height: isDesktop ? Dimensions.paddingSizeDefault : 0),
          ]),
        ) : const SizedBox(),
        if (checkoutController.restaurant != null && checkoutController.orderType != 'dine_in') ...[
          const SizedBox(height: Dimensions.paddingSizeSmall),
          _buildEstimatedDeliveryBanner(context, checkoutController, isDesktop),
        ],
        const SizedBox(height: Dimensions.paddingSizeSmall),

        ///Dine in Estimated Arrival Time
        EstimatedArrivalTimeWidget(checkoutController: checkoutController),

        /// Time Slot
        TimeSlotSection(fromCart: fromCart, checkoutController: checkoutController, tomorrowClosed: tomorrowClosed, todayClosed: todayClosed, tooltipController2: tooltipController2),

        ///Delivery Address
        DeliverySection(
          checkoutController: checkoutController,
          locationController: locationController, guestNameTextEditingController: guestNameTextEditingController,
          guestNumberTextEditingController: guestNumberTextEditingController, guestNumberNode: guestNumberNode,
          guestEmailController: guestEmailController, guestEmailNode: guestEmailNode,
        ),
        const SizedBox(height: Dimensions.paddingSizeSmall),

        /// Coupon
        !ResponsiveHelper.isDesktop(context) && !isGuestLoggedIn ? CouponSection(
          charge: charge, checkoutController: checkoutController, price: price,
          discount: discount, addOns: addOns, deliveryCharge: deliveryCharge, total: total,
        ) : const SizedBox(),
        SizedBox(height: !ResponsiveHelper.isDesktop(context) ? Dimensions.paddingSizeSmall : 0),

        ///DmTips
        DeliveryManTipsSection(
          takeAway: takeAway, tooltipController3: tooltipController3, checkoutController: checkoutController,
          totalPrice: total, onTotalChange: (double price) => total + price,
        ),

        ///payment..
        Column(children: [
          isDesktop ? PaymentSection(
            isCashOnDeliveryActive: isCashOnDeliveryActive, isDigitalPaymentActive: isDigitalPaymentActive,
            isWalletActive: isWalletActive, total: total, checkoutController: checkoutController, isOfflinePaymentActive: isOfflinePaymentActive,
          ) : const SizedBox(),
        ]),

        isDesktop ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: Dimensions.paddingSizeLarge),

          Text('additional_note'.tr, style: robotoMedium),
          const SizedBox(height: Dimensions.paddingSizeSmall),

          CustomTextFieldWidget(
            controller: checkoutController.noteController,
            hintText: 'share_any_specific_delivery_details_here'.tr,
            showLabelText: false,
            maxLines: 3,
            inputType: TextInputType.multiline,
            inputAction: TextInputAction.done,
            capitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: Dimensions.paddingSizeLarge),
        ]) : const SizedBox(),

      ]);
    });
  }

  Widget _buildEstimatedDeliveryBanner(BuildContext context, CheckoutController checkoutController, bool isDesktop) {
    final bool isTakeAway = checkoutController.orderType == 'take_away';
    final bool isScheduled = (checkoutController.restaurant?.scheduleOrder ?? false) &&
        (checkoutController.selectedDateSlot != 0 || (checkoutController.selectedTimeSlot != null && checkoutController.selectedTimeSlot != 0)) &&
        checkoutController.preferableTime.isNotEmpty &&
        checkoutController.preferableTime != 'Not Available';

    String etaText;
    if (isScheduled) {
      etaText = '${isTakeAway ? 'Scheduled pickup' : 'Scheduled delivery'}: ${checkoutController.preferableTime}';
    } else {
      final rawTime = checkoutController.restaurant?.deliveryTime?.trim() ?? '';
      String formattedTime;
      if (rawTime.isEmpty) {
        formattedTime = '25 - 35 mins';
      } else if (rawTime.toLowerCase().contains('min')) {
        formattedTime = rawTime;
      } else {
        formattedTime = '${rawTime.replaceAll('-', ' - ')} mins';
      }
      etaText = '${isTakeAway ? 'Estimated pickup' : 'Estimated delivery'}: $formattedTime';
    }

    return Container(
      width: context.width,
      margin: EdgeInsets.symmetric(horizontal: isDesktop ? 0 : Dimensions.fontSizeDefault),
      padding: const EdgeInsets.symmetric(horizontal: Dimensions.paddingSizeDefault, vertical: Dimensions.paddingSizeSmall + 2),
      decoration: BoxDecoration(
        color: Theme.of(context).primaryColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(Dimensions.radiusDefault),
        border: Border.all(color: Theme.of(context).primaryColor.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Theme.of(context).primaryColor.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.access_time_filled_rounded, size: 18, color: Theme.of(context).primaryColor),
          ),
          const SizedBox(width: Dimensions.paddingSizeSmall),
          Expanded(
            child: Text(
              etaText,
              style: robotoMedium.copyWith(
                fontSize: Dimensions.fontSizeDefault,
                color: Theme.of(context).textTheme.bodyLarge?.color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
