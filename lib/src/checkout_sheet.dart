import 'package:flutter/material.dart';

/// How `DivPayCheckout.open` shows the checkout.
enum DivPayPresentation {
  /// A full-screen page with a title bar and a close button.
  fullScreen,

  /// A sheet that slides up over the app, which stays visible, dimmed, above
  /// it. It has a handle instead of a title bar.
  sheet,
}

/// The height of the sheet when `DivPayCheckout.open` is not told one, as a
/// fraction of the screen below the status bar.
const double divPayDefaultSheetHeightFactor = 0.8;

/// The lowest `sheetHeightFactor` that `DivPayCheckout.open` accepts.
const double divPayMinSheetHeightFactor = 0.5;

/// The highest `sheetHeightFactor` that `DivPayCheckout.open` accepts: all of
/// the screen below the status bar.
const double divPayMaxSheetHeightFactor = 1;

/// Returns [value] when it is a sheet height `DivPayCheckout.open` accepts,
/// and throws a [RangeError] (an [ArgumentError]) otherwise.
double divPayCheckSheetHeightFactor(double value) {
  // Written so that NaN, which compares false with everything, is refused.
  if (value >= divPayMinSheetHeightFactor &&
      value <= divPayMaxSheetHeightFactor) {
    return value;
  }
  throw RangeError.value(
    value,
    'sheetHeightFactor',
    'must be from $divPayMinSheetHeightFactor to $divPayMaxSheetHeightFactor',
  );
}

/// The colours and the shape of the checkout sheet.
@immutable
class DivPaySheetStyle {
  /// Creates a style; whatever is left out keeps its default.
  const DivPaySheetStyle({
    this.backgroundColor = Colors.white,
    this.handleColor = Colors.black26,
    this.cornerRadius = 20,
  });

  /// The colour behind the handle and the page. The hosted page is white, so
  /// another colour shows only in the strip around the handle.
  final Color backgroundColor;

  /// The colour of the handle.
  final Color handleColor;

  /// The radius of the two top corners.
  final double cornerRadius;

  @override
  bool operator ==(Object other) =>
      other is DivPaySheetStyle &&
      other.backgroundColor == backgroundColor &&
      other.handleColor == handleColor &&
      other.cornerRadius == cornerRadius;

  @override
  int get hashCode => Object.hash(backgroundColor, handleColor, cornerRadius);
}

/// Slides [child] up over the app in a [DivPayCheckoutSheet], and completes
/// with what it pops, or with null when the customer closed it: by dragging
/// the handle down, tapping the dimmed app, or going back.
Future<T?> divPayShowCheckoutSheet<T>(
  BuildContext context, {
  required Widget child,
  required double heightFactor,
  required bool enableDragToClose,
  required DivPaySheetStyle style,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true, // as tall as we say, not half the screen
    useSafeArea: true,
    barrierColor: Colors.black54,
    // Flutter's own dragging listens on the whole sheet and would win over
    // the WebView, so scrolling the payment page down would close it. The
    // sheet below listens on its handle only.
    enableDrag: false,
    showDragHandle: false,
    // The sheet below draws its own surface, because it moves with the drag.
    backgroundColor: Colors.transparent,
    elevation: 0,
    builder: (_) => FractionallySizedBox(
      heightFactor: heightFactor,
      child: DivPayCheckoutSheet(
        enableDragToClose: enableDragToClose,
        style: style,
        child: child,
      ),
    ),
  );
}

/// The sheet `DivPayCheckout.open` shows for [DivPayPresentation.sheet]:
/// rounded at the top, with a handle above [child].
///
/// Dragging the handle down closes the route it is in. Only the handle
/// listens for it, so scrolling inside [child] never moves the sheet.
class DivPayCheckoutSheet extends StatefulWidget {
  /// Creates the sheet. It fills the space it is given.
  const DivPayCheckoutSheet({
    required this.child,
    this.enableDragToClose = true,
    this.style = const DivPaySheetStyle(),
    super.key,
  });

  /// What the sheet shows below its handle.
  final Widget child;

  /// Whether dragging the handle down closes the sheet. When false the handle
  /// is not drawn, because there is nothing to drag.
  final bool enableDragToClose;

  /// The colours and the shape.
  final DivPaySheetStyle style;

  @override
  State<DivPayCheckoutSheet> createState() => _DivPayCheckoutSheetState();
}

class _DivPayCheckoutSheetState extends State<DivPayCheckoutSheet>
    with SingleTickerProviderStateMixin {
  /// A drag released faster than this, in logical pixels a second, closes the
  /// sheet; a slower one closes it past half its height. Both are what
  /// Flutter's own bottom sheet does.
  static const double _closeVelocity = 700;
  static const double _closeFraction = 0.5;

  /// How far down the sheet is dragged, as a fraction of its height.
  late final AnimationController _drag = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  );

  @override
  void dispose() {
    _drag.dispose();
    super.dispose();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final height = context.size?.height ?? 0;
    if (height > 0) _drag.value += details.delta.dy / height;
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.velocity.pixelsPerSecond.dy;
    final close = velocity > _closeVelocity ||
        (velocity > -_closeVelocity && _drag.value > _closeFraction);
    if (close) {
      _close();
    } else {
      _settle();
    }
  }

  void _settle() => _drag.animateTo(0, curve: Curves.easeOut);

  /// Goes back, like the Back button. The sheet stays where it was dragged to
  /// and the route slides it out from there.
  Future<void> _close() async {
    final closed = await Navigator.of(context).maybePop();
    if (!closed && mounted) _settle();
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    return AnimatedBuilder(
      animation: _drag,
      builder: (_, child) => FractionalTranslation(
        translation: Offset(0, _drag.value),
        child: child,
      ),
      child: Material(
        color: style.backgroundColor,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(style.cornerRadius),
        ),
        child: Column(
          children: [
            _buildHandle(context),
            Expanded(child: widget.child),
          ],
        ),
      ),
    );
  }

  Widget _buildHandle(BuildContext context) {
    final canDrag = widget.enableDragToClose;
    final strip = Container(
      width: double.infinity,
      height: 24,
      alignment: Alignment.center,
      child: canDrag
          ? Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: widget.style.handleColor,
                borderRadius: BorderRadius.circular(2),
              ),
            )
          : null,
    );
    if (!canDrag) return strip;
    return Semantics(
      container: true,
      button: true,
      label: MaterialLocalizations.of(context).closeButtonLabel,
      // A screen reader cannot drag, so it gets a tap. Touch has no tap here.
      onTap: _close,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onVerticalDragUpdate: _onDragUpdate,
        onVerticalDragEnd: _onDragEnd,
        onVerticalDragCancel: _settle,
        child: strip,
      ),
    );
  }
}
