import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:lifetime/core/failures/failure.dart';
import 'package:lifetime/core/usecases/usecase.dart';
import 'package:lifetime/core/utils/missing_backup_files.dart';
import 'package:lifetime/features/milestones/domain/usecases/export_bitacora_usecase.dart';
import 'package:lifetime/features/milestones/domain/usecases/export_bitacora_zip_usecase.dart';
import 'package:lifetime/features/settings/presentation/bloc/export_cubit.dart';

class MockExportBitacoraUseCase extends Mock implements ExportBitacoraUseCase {}
class MockExportBitacoraZipUseCase extends Mock
    implements ExportBitacoraZipUseCase {}

void main() {
  late MockExportBitacoraUseCase mockUseCase;
  late MockExportBitacoraZipUseCase mockZipUseCase;
  late ExportCubit cubit;

  const tResult = ExportResult(
    json: '{"version":"1.0","milestones":[]}',
    markdown: '# Mi Bitácora — LifeTime',
  );

  setUpAll(() {
    registerFallbackValue(const NoParams());
  });

  setUp(() {
    mockUseCase = MockExportBitacoraUseCase();
    mockZipUseCase = MockExportBitacoraZipUseCase();
    cubit = ExportCubit(mockUseCase, mockZipUseCase);
  });

  tearDown(() => cubit.close());

  test('initial state is ExportIdle', () {
    expect(cubit.state, const ExportIdle());
  });

  test('export emits [ExportLoading, ExportReady] on success', () async {
    when(() => mockUseCase(any())).thenAnswer((_) async => const Right(tResult));
    final done = expectLater(
      cubit.stream,
      emitsInOrder([const ExportLoading(), const ExportReady(tResult)]),
    );
    await cubit.export();
    await done;
  });

  test('export emits [ExportLoading, ExportError] when use case returns Left',
      () async {
    when(() => mockUseCase(any()))
        .thenAnswer((_) async => const Left(NetworkFailure('timeout')));
    final done = expectLater(
      cubit.stream,
      emitsInOrder([const ExportLoading(), const ExportError('timeout')]),
    );
    await cubit.export();
    await done;
  });

  test('export emits [ExportLoading, ExportError] when use case throws unexpectedly',
      () async {
    when(() => mockUseCase(any())).thenThrow(Exception('crash'));
    final done = expectLater(
      cubit.stream,
      emitsInOrder([const ExportLoading(), isA<ExportError>()]),
    );
    await cubit.export();
    await done;
  });

  test('ExportReady holds the ExportResult returned by the use case', () async {
    when(() => mockUseCase(any())).thenAnswer((_) async => const Right(tResult));
    await cubit.export();
    final state = cubit.state;
    expect(state, isA<ExportReady>());
    expect((state as ExportReady).result, equals(tResult));
  });

  test('ExportIdle equality', () {
    expect(const ExportIdle(), equals(const ExportIdle()));
  });

  test('ExportLoading equality', () {
    expect(const ExportLoading(), equals(const ExportLoading()));
  });

  test('ExportReady equality holds for same result', () {
    expect(
      const ExportReady(tResult),
      equals(const ExportReady(tResult)),
    );
  });

  test('ExportError equality holds for same message', () {
    expect(
      const ExportError('msg'),
      equals(const ExportError('msg')),
    );
  });

  test('ExportError message is accessible', () {
    const state = ExportError('something went wrong');
    expect(state.message, equals('something went wrong'));
  });

  test('exportZip emits [ExportLoading, ExportZipReady] on success', () async {
    const zip = ZipExportResult(
      zipPath: '/tmp/lifetime.zip',
      missingFiles: [
        MissingBackupFile(label: 'voz ms-1', path: '/tmp/missing.m4a'),
      ],
    );
    when(() => mockZipUseCase(any())).thenAnswer((_) async => const Right(zip));
    final done = expectLater(
      cubit.stream,
      emitsInOrder([
        const ExportLoading(),
        const ExportZipReady('/tmp/lifetime.zip', [
          MissingBackupFile(label: 'voz ms-1', path: '/tmp/missing.m4a'),
        ]),
      ]),
    );
    await cubit.exportZip();
    await done;
  });
}
