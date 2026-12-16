import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/network/booking_api.dart';
import '../../shared/hub_widgets.dart';
import '../../shared/remote_bloc.dart';
import '../../shared/remote_view.dart';
import '../bookings/booking_details_page.dart';

class DocumentBloc extends RemoteBloc {
  DocumentBloc(BookingApi api, {this.bookingId}) : super(api, '/documents');

  final int? bookingId;

  @override
  Future<Json> fetch(Json query) =>
      super.fetch({...query, if (bookingId != null) 'booking_id': bookingId});

  Future<void> upload(PlatformFile file) async {
    final bytes = await file.readAsBytes();
    await api.request(
      '/documents/upload',
      method: 'POST',
      data: FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: file.name),
        if (bookingId != null) 'booking_id': bookingId,
      }),
    );
  }
}

class DocumentsPage extends StatefulWidget {
  const DocumentsPage({super.key});

  @override
  State<DocumentsPage> createState() => _DocumentsPageState();
}

class _DocumentsPageState extends State<DocumentsPage> {
  bool _uploading = false;

  @override
  Widget build(BuildContext context) {
    final bloc = context.watch<DocumentBloc>();
    final state = bloc.state;
    return Scaffold(
      appBar: AppBar(title: const Text('Documents')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _uploading ? null : () => _upload(bloc),
        icon: const HubSvgIcon('actions/upload'),
        label: Text(_uploading ? 'Uploading…' : 'Upload'),
      ),
      body: RemoteView(
        state: state,
        retry: () => bloc.add(const LoadRemote()),
        onRefresh: bloc.refresh,
        child: () => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (state.rows.isEmpty)
              const EmptyMessage(
                'No documents',
                'Upload a ticket, itinerary or screenshot to look for booking details.',
              ),
            for (final document in state.rows)
              ListTile(
                leading: const HubSvgIcon('actions/download'),
                title: Text(document['original_name'] as String),
                subtitle: Text(label(document['processing_status'])),
                onTap: () => perform(context, () async {
                  final current = await bloc.api.object(
                    '/documents/${document['id']}',
                  );
                  if (context.mounted) {
                    await openWebLink(
                      context,
                      current['download_url'] as String,
                    );
                  }
                }),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Delete document',
                  onPressed: () => _delete(bloc, document),
                ),
              ),
            if (state.page < state.lastPage)
              TextButton(
                onPressed: state.loading
                    ? null
                    : () => bloc.add(const LoadRemote(append: true)),
                child: const Text('Load more'),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _upload(DocumentBloc bloc) async {
    setState(() => _uploading = true);
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'heic'],
      );
      if (picked == null || !mounted) return;
      final size = await picked.length();
      if (!mounted) return;
      if (size == null || size > 10 * 1024 * 1024) {
        showMessage(context, 'Choose a document under 10 MB.');
        return;
      }
      await perform(context, () async {
        await bloc.upload(picked);
        if (!bloc.isClosed) bloc.add(const LoadRemote());
      });
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _delete(DocumentBloc bloc, Json document) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Delete this document?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    await perform(context, () async {
      await bloc.api.request('/documents/${document['id']}', method: 'DELETE');
      if (!bloc.isClosed) bloc.add(const LoadRemote());
    });
  }
}
