class Medication {
  final String name;
  final String dosage;
  final String instruction;
  final List<String> times; // e.g. ["08:00", "13:00", "20:00"]

  const Medication({
    required this.name,
    required this.dosage,
    required this.instruction,
    required this.times,
  });
}

class Prescription {
  final String id;
  final String patientName;
  final String doctorName;
  final String createdAtLabel;
  final List<Medication> meds;

  const Prescription({
    required this.id,
    required this.patientName,
    required this.doctorName,
    required this.createdAtLabel,
    required this.meds,
  });
}
