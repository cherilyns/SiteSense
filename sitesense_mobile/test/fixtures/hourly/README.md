# Synthetic hourly-transfer fixture

These records are invented software-test inputs, not sensor measurements.
Seven dated rows cross UTC midnight, omit the 01:00 hour, and include negative
temperature and invalid irradiance/temperature fields. One undated row remains
outside calendar queries. Headers and record sizes exercise 160-byte chunk
assembly. `flutter test` reads these files without an environment variable.
