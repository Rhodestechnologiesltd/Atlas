import 'dart:io';

import 'package:flutter/material.dart';

import '../core/reel_api.dart';
import '../theme.dart';

/// A picked photo or video as a rounded tile, with an optional number and remove button.
class MediaThumb extends StatelessWidget {
  const MediaThumb({super.key, required this.media, this.index, this.onRemove, this.width = 96, this.dimmed = false});
  final PickedMedia media;
  final int? index;
  final VoidCallback? onRemove;
  final double width;
  final bool dimmed;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: dimmed ? 0.35 : 1,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            width: width,
            child: Stack(fit: StackFit.expand, children: [
              if (media.isVideo)
                Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AtColors.surfaceHigh, AtColors.forest],
                    ),
                  ),
                  child: const Icon(Icons.play_circle_fill_rounded, size: 30, color: AtColors.cyan),
                )
              else
                Image.file(File(media.path), fit: BoxFit.cover, cacheWidth: 300),
              if (index != null)
                Positioned(
                  left: 6,
                  top: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(gradient: AtColors.brandGradient, borderRadius: BorderRadius.circular(10)),
                    child: Text('$index', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                  ),
                ),
              if (onRemove != null)
                Positioned(
                  top: 6,
                  right: 6,
                  child: GestureDetector(
                    onTap: onRemove,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                      child: const Icon(Icons.close_rounded, size: 14),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      );
}

