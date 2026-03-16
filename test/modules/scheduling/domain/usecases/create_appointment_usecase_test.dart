import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:bellory/modules/scheduling/domain/usecases/create_appointment_usecase.dart';
import 'package:bellory/modules/scheduling/domain/repositories/scheduling_repository.dart';
import 'package:bellory/modules/scheduling/domain/repositories/manual_block_repository.dart';
import 'package:bellory/modules/scheduling/domain/entities/appointment.dart';

class MockSchedulingRepository extends Mock
    implements SchedulingRepository {}

class MockManualBlockRepository extends Mock
    implements ManualBlockRepository {}

void main() {
  late MockSchedulingRepository repository;
  late MockManualBlockRepository manualBlockRepository;
  late CreateAppointmentUseCase useCase;

  setUpAll(() {
    registerFallbackValue(Appointment(
      id: '',
      tenantId: '',
      professionalId: '',
      clientId: '',
      serviceId: '',
      scheduledStart: DateTime(2020),
      scheduledEnd: DateTime(2020, 1, 1),
      finalPrice: 0,
      finalDuration: 0,
      status: AppointmentStatus.pending,
      createdAt: DateTime(2020),
    ));
  });

  setUp(() {
    repository = MockSchedulingRepository();
    manualBlockRepository = MockManualBlockRepository();
    useCase = CreateAppointmentUseCase(repository, manualBlockRepository: manualBlockRepository);
  });

  test('Should create when no conflict', () async {

    final appointment = Appointment(
      id: '1',
      tenantId: 't1',
      professionalId: 'p1',
      clientId: 'c1',
      serviceId: 's1',
      scheduledStart: DateTime.now().add(const Duration(days: 1)),
      scheduledEnd: DateTime.now().add(const Duration(days: 1, hours: 1)),
      finalPrice: 100,
      finalDuration: 60,
      status: AppointmentStatus.pending,
      createdAt: DateTime.now(),
    );

    when(() => repository.getByProfessionalAndDate(
      professionalId: any(named: 'professionalId'),
      date: any(named: 'date'),
    )).thenAnswer((_) async => []);

    when(() => manualBlockRepository.getByProfessionalAndPeriod(
      professionalId: any(named: 'professionalId'),
      start: any(named: 'start'),
      end: any(named: 'end'),
    )).thenAnswer((_) async => []);

    when(() => repository.create(any()))
        .thenAnswer((_) async {});

    await useCase.call(appointment);

    verify(() => repository.create(appointment)).called(1);
  });
}
