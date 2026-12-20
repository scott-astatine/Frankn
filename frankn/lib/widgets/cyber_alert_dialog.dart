import 'package:flutter/material.dart';
import 'package:frankn/utils/utils.dart';

InputDecoration cyberDialogInputDecoration({
  String? labelText,
  String? hintText,
  Widget? suffixIcon,
}) {
  const radius = BorderRadius.all(Radius.circular(12));
  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    suffixIcon: suffixIcon,
    filled: true,
    fillColor: const Color(0xFF0B0C10),
    labelStyle: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
    hintStyle: const TextStyle(color: Colors.white38),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    enabledBorder: const OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: Color(0x33FFFFFF)),
    ),
    focusedBorder: const OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: AppColors.accentPrimary, width: 1.4),
    ),
    disabledBorder: const OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: Color(0x1FFFFFFF)),
    ),
    errorBorder: const OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: AppColors.accentError),
    ),
    focusedErrorBorder: const OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: AppColors.accentError, width: 1.4),
    ),
  );
}

class CyberAlertDialog extends StatelessWidget {
  final String title;
  final Widget content;
  final List<Widget> actions;
  final Color borderColor;
  final Color titleColor;
  final IconData? icon;

  const CyberAlertDialog({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
    this.borderColor = AppColors.accentSecondary,
    this.titleColor = AppColors.accentSecondary,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.70;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight, maxWidth: 560),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF14151B),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: borderColor.withValues(alpha: 0.42)),
            boxShadow: const [
              BoxShadow(
                color: Colors.black54,
                blurRadius: 28,
                offset: Offset(0, 12),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(height: 2, color: borderColor.withValues(alpha: 0.8)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
                  child: Row(
                    children: [
                      if (icon != null) ...[
                        Icon(icon, color: titleColor, size: 21),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            color: titleColor,
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                            letterSpacing: 1.25,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  fit: FlexFit.loose,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: DefaultTextStyle(
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                      child: content,
                    ),
                  ),
                ),
                if (actions.isNotEmpty) ...[
                  const Divider(height: 1, color: Color(0xFF292A31)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: actions,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
