import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/theme/coach_art.dart';
import 'package:study_coach/core/widgets/shared.dart';
import 'package:study_coach/core/widgets/strings.dart';
import 'package:study_coach/features/lectures/data/lectures.dart';
import 'package:study_coach/features/lectures/domain/upload.dart';

class UploadScreen extends ConsumerStatefulWidget {
  const new(this.course, {super.key});
  final int course;
  @override
  ConsumerState<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends ConsumerState<UploadScreen> {
  final title = TextEditingController();
  final form = GlobalKey<FormState>();
  late final upload = UploadController(
    ref.read(apiClientProvider),
    ref.read(pickerProvider),
  );
  @override
  void dispose() {
    title.dispose();
    upload.dispose();
    super.dispose();
  }

  Future<void> choose() async {
    final name = await upload.choose();
    if (mounted && name != null) title.text = name;
  }

  Future<void> send() async {
    if (!form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final id = await upload.upload(widget.course, title.text);
    if (mounted && id != null) {
      ref.invalidate(lecturesProvider(widget.course));
      context.replace('/courses/${widget.course}/lectures/$id');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Scaffold(
      appBar: AppBar(title: Text(t.upload)),
      body: PageWidth(
        ListenableBuilder(
          listenable: upload,
          builder: (context, _) => Form(
            key: form,
            child: ListView(
              padding: gutters,
              children: [
                Text(
                  upload.file == null ? t.findLecture : t.fileReady,
                  style: context.fonts.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  t.uploadHint,
                  style: context.fonts.bodyMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.colors.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: context.colors.outlineVariant),
                  ),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.all(20),
                    child: Column(
                      children: [
                        SizedBox(
                          height: 144,
                          child: Stack(
                            alignment: AlignmentDirectional.center,
                            children: [
                              const Positioned.fill(child: Orbit()),
                              const SubjectArt(1, size: 140),
                              if (upload.file != null)
                                Align(
                                  alignment: const AlignmentDirectional(
                                    .47,
                                    .88,
                                  ),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: context.colors.secondary,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: context.colors.surface,
                                        width: 3,
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsetsDirectional.all(
                                        5,
                                      ),
                                      child: Icon(
                                        Icons.check_rounded,
                                        size: 19,
                                        color: context.colors.onSecondary,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (upload.file != null) ...[
                          Text(
                            upload.file!.name,
                            textAlign: TextAlign.center,
                            style: context.fonts.titleMedium,
                          ),
                          const SizedBox(height: 4),
                        ],
                        Text(
                          t.formats,
                          style: context.fonts.bodySmall,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 18),
                        if (upload.file == null)
                          FilledButton.icon(
                            key: const Key('choose-file'),
                            onPressed: upload.picking ? null : choose,
                            icon: const Icon(Icons.attach_file_rounded),
                            label: Text(t.choose),
                          )
                        else
                          TextButton.icon(
                            key: const Key('choose-file'),
                            onPressed: upload.picking || upload.busy
                                ? null
                                : choose,
                            icon: const Icon(Icons.swap_horiz_rounded),
                            label: Text(t.change),
                          ),
                      ],
                    ),
                  ),
                ),
                if (upload.file != null) ...[
                  const SizedBox(height: 24),
                  TextFormField(
                    controller: title,
                    enabled: !upload.busy,
                    decoration: InputDecoration(labelText: t.title),
                    validator: (s) =>
                        s == null || s.trim().isEmpty || s.trim().length > 200
                        ? t.invalidTitle
                        : null,
                  ),
                ],
                if (upload.error != null) errorMessage(context, upload.error!),
                const SizedBox(height: 24),
                if (upload.busy) ...[
                  LinearProgressIndicator(
                    value: upload.progress,
                    semanticsLabel: t.uploading,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${t.uploading} \u2066${(100 * upload.progress!).round()}%\u2069',
                  ),
                  TextButton(onPressed: upload.cancel, child: Text(t.cancel)),
                ] else if (upload.file != null)
                  FilledButton.icon(
                    key: const Key('send-file'),
                    onPressed: upload.picking ? null : send,
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: Text(t.upload),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget errorMessage(BuildContext context, UploadError error) {
    final t = context.t;
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 16),
      child: Semantics(
        liveRegion: true,
        child: Text(switch (error) {
          UploadError.size => t.tooBig,
          UploadError.unsupported => t.unsupported,
          UploadError.unreadable => t.unreadable,
          UploadError.failed => t.uploadFailure,
          UploadError.offline => t.offline,
          UploadError.access => t.access,
        }, style: TextStyle(color: context.colors.error)),
      ),
    );
  }
}
