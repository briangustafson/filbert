import 'package:material_ui/material_ui.dart';

import '../../photos/domain/project_image.dart';
import '../../photos/ui/image_thumbnail.dart';

/// What the painter chose in [showFinalPaintingPicker].
sealed class FinalPaintingChoice {
  const FinalPaintingChoice();
}

/// This photo is the final painting.
class FinalPaintingPicked extends FinalPaintingChoice {
  const FinalPaintingPicked(this.imageId);

  final String imageId;
}

/// Complete without a final painting.
class FinalPaintingSkipped extends FinalPaintingChoice {
  const FinalPaintingSkipped();
}

/// Asks which photo is the final painting while completing a project
/// (m7-design §3.2): [images] as thumbnails, newest first, with Skip and
/// Cancel. Null when cancelled (Cancel, Escape or a tap outside).
Future<FinalPaintingChoice?> showFinalPaintingPicker(
  BuildContext context,
  List<ProjectImage> images,
) {
  DateTime taken(ProjectImage i) => i.capturedAt ?? i.createdAt;
  final newestFirst = [...images]
    ..sort((a, b) {
      final order = taken(b).compareTo(taken(a));
      return order != 0 ? order : b.id.compareTo(a.id);
    });
  return showDialog<FinalPaintingChoice>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Choose the final painting'),
      content: SizedBox(
        width: 480,
        child: GridView.builder(
          shrinkWrap: true,
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 140,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
          ),
          itemCount: newestFirst.length,
          itemBuilder: (context, i) {
            final image = newestFirst[i];
            return Semantics(
              label: 'Photo',
              button: true,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ImageThumbnail(image: image),
                    Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        key: ValueKey('final-pick-${image.id}'),
                        onTap: () =>
                            Navigator.of(context)
                                .pop(FinalPaintingPicked(image.id)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () =>
              Navigator.of(context).pop(const FinalPaintingSkipped()),
          child: const Text('Skip'),
        ),
      ],
    ),
  );
}
