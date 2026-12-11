"""Portable integration tests for the legacy-file conversion tool."""
from pathlib import Path
import importlib.util
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('partition_tool', ROOT / 'tools/split_power_hourly.py')
tool = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tool)


class PartitionTest(unittest.TestCase):
    def test_preserves_rows_at_hour_boundary_and_unknown_dates(self):
        header = b'unix_ms,uptime_ms,temperature_c\r\n'
        records = [b'1796342340000,60,-0.062500', b'1796342400000,120,1.250000',
                   b'0,180,', b'invalid,240,2.000000']
        with tempfile.TemporaryDirectory() as tmp:
            source = Path(tmp) / 'POWER.CSV'
            original = header + b'\r\n'.join(records) + b'\r\n'
            source.write_bytes(original)
            output = Path(tmp) / 'hourly'
            result = tool.partition(source, output)
            self.assertEqual(result['total_records'], 4)
            self.assertEqual(result['undated_records'], 2)
            self.assertEqual(source.read_bytes(), original)
            for record in records[:2]:
                hour = int(record.split(b',')[0]) // 3600000
                self.assertEqual((output / f'H{hour:07d}.CSV').read_bytes(),
                                 header.rstrip(b'\r\n') + b'\n' + record + b'\n')
            self.assertEqual((output / 'UNDATED.CSV').read_bytes(),
                             header.rstrip(b'\r\n') + b'\n' + b'\n'.join(records[2:]) + b'\n')
            with self.assertRaises(FileExistsError):
                tool.partition(source, output)

    def test_rejects_unrecognized_header(self):
        with tempfile.TemporaryDirectory() as tmp:
            source = Path(tmp) / 'wrong.csv'
            source.write_text('timestamp,value\n0,1\n')
            with self.assertRaisesRegex(ValueError, 'unix_ms'):
                tool.partition(source, Path(tmp) / 'output')


if __name__ == '__main__':
    unittest.main()
