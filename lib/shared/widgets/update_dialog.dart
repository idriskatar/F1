import 'package:material_ui/material_ui.dart';

import '../../core/app_info.dart';
import '../../core/services/update_service.dart';
import '../../core/theme/app_theme.dart';
import '../open_url.dart';

/// Yeni sürüm bilgisi, platforma uygun doğrudan indirme paketi ve sürüm notlarını gösterir.
Future<void> showUpdateDialog(BuildContext context, UpdateInfo info) {
  final asset = info.recommendedAsset;
  final sizeText = asset == null ? '' : formatAssetSize(asset.sizeBytes);
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Row(children: [
        Icon(Icons.system_update_rounded, color: AppColors.red, size: 22),
        const SizedBox(width: 10),
        Expanded(child: Text('Yeni sürüm: v${info.version}', style: const TextStyle(fontWeight: FontWeight.w900))),
      ]),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 380),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(
              'Mevcut sürüm: v$appVersion → v${info.version}',
              style: TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w700),
            ),
            if (asset != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.green.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.green.withValues(alpha: .35)),
                ),
                child: Row(children: [
                  Icon(Icons.download_for_offline_rounded, color: AppColors.green, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(
                        asset.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                      if (sizeText.isNotEmpty)
                        Text(
                          'Bu cihaz için önerilen paket · $sizeText',
                          style: TextStyle(color: AppColors.muted, fontSize: 11),
                        ),
                    ]),
                  ),
                ]),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              'SÜRÜM NOTLARI',
              style: TextStyle(color: AppColors.muted, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.0),
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surface2,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                info.notes.isEmpty ? 'Yeni sürüm yayımlandı.' : info.notes,
                style: const TextStyle(fontSize: 12, height: 1.5),
              ),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Kapat')),
        if (asset != null)
          TextButton(
            onPressed: () async {
              final navigator = Navigator.of(dialogContext);
              await openExternalUrl(info.url);
              if (dialogContext.mounted) navigator.pop();
            },
            child: const Text('Release sayfası'),
          ),
        FilledButton.icon(
          onPressed: () async {
            final navigator = Navigator.of(dialogContext);
            await openExternalUrl(asset?.downloadUrl ?? info.url);
            if (dialogContext.mounted) navigator.pop();
          },
          icon: const Icon(Icons.download_rounded, size: 18),
          label: Text(asset != null ? 'Doğrudan indir' : 'İndir'),
        ),
      ],
    ),
  );
}

/// Açılışta yeni sürüm bulunduğunda üstte gösterilen kapatılabilir bildirim şeridi.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key, required this.info, required this.onInspect, required this.onDismiss});

  final UpdateInfo info;
  final VoidCallback onInspect;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) => Container(
        key: const Key('update-banner'),
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.green.withValues(alpha: .45)),
        ),
        child: Row(children: [
          Icon(Icons.system_update_rounded, color: AppColors.green, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Yeni sürüm hazır: v${info.version}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            ),
          ),
          TextButton(
            key: const Key('update-banner-inspect'),
            onPressed: onInspect,
            child: const Text('İncele'),
          ),
          IconButton(
            key: const Key('update-banner-dismiss'),
            tooltip: 'Kapat',
            visualDensity: VisualDensity.compact,
            onPressed: onDismiss,
            icon: Icon(Icons.close_rounded, size: 18, color: AppColors.muted),
          ),
        ]),
      );
}
