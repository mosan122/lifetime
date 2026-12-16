import '../models/milestone_model.dart';
import 'milestone_remote_datasource.dart';

/// Sin Supabase: no sube hitos ni llama al biógrafo en la nube.
class NoCloudMilestoneRemoteDataSource implements MilestoneRemoteDataSource {
  @override
  Future<BiographerResult> callBiographerNarrative({
    required String userNote,
    required DateTime date,
    String? location,
    String? imageBase64,
  }) async =>
      (title: '', narrative: '');

  @override
  Future<MilestoneModel> insertMilestone(Map<String, dynamic> data) {
    throw UnsupportedError('insertMilestone no disponible sin nube');
  }

  @override
  Future<MilestoneModel> upsertMilestone(String id, Map<String, dynamic> data) {
    throw UnsupportedError('upsertMilestone no disponible sin nube');
  }

  @override
  Future<List<MilestoneModel>> fetchMilestones() async => const [];

  @override
  Future<MilestoneModel> fetchMilestoneById(String id) {
    throw UnsupportedError('fetchMilestoneById no disponible sin nube');
  }

  @override
  Future<void> deleteMilestone(String id) async {}

  @override
  Future<MilestoneModel> updateMilestone(String id, Map<String, dynamic> data) {
    throw UnsupportedError('updateMilestone no disponible sin nube');
  }
}
