import 'package:flutter/material.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

/// Numbered glass panel that groups a section of the card form.
class FormSection extends StatelessWidget {
  final int step;
  final String title;
  final IconData icon;
  final List<Widget> children;
  const FormSection({super.key, required this.step, required this.title, required this.icon, required this.children});
  static const _grads = [C.goldGradient, C.oceanGradient, C.sunsetGradient, C.emberGradient];
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Glass(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, gradient: _grads[(step - 1) % _grads.length]),
                child: Text('$step', style: T.h3.copyWith(color: C.obsidian, fontSize: 13)),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(title, style: T.h2.copyWith(fontSize: 17))),
              Icon(icon, size: 18, color: C.muted),
            ]),
            const SizedBox(height: 14),
            ...children,
          ]),
        ),
      ).rise(step.clamp(0, 4));
}
