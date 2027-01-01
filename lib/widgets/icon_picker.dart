import 'package:material_ui/material_ui.dart';
import 'package:guess_it/theme/app_theme.dart';
import 'package:guess_it/utils/icon_mapping.dart';

/// Shows every deck icon in a grid. Returns the chosen icon's storage key,
/// or null if the player cancelled.
Future<String?> showIconPicker(BuildContext context, String selectedKey) {
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Choose an icon'),
      content: SizedBox(
        width: double.maxFinite,
        height: MediaQuery.of(context).size.height * 0.6,
        child: GridView.builder(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            childAspectRatio: 0.85,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          itemCount: IconMapping.availableIcons.length,
          itemBuilder: (context, index) {
            final name = IconMapping.availableIcons.keys.elementAt(index);
            final icon = IconMapping.availableIcons.values.elementAt(index);
            final key = IconMapping.displayNameToKey(name);
            final selected = key == selectedKey;
            return InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => Navigator.pop(context, key),
              child: Container(
                decoration: BoxDecoration(
                  color: selected ? AppColors.shade50 : null,
                  border: Border.all(
                    color: selected ? AppColors.shade700 : Colors.grey.shade300,
                    width: 2,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.all(6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 24, color: AppColors.shade700),
                    const SizedBox(height: 4),
                    Text(
                      name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 10),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 2,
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
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    ),
  );
}
