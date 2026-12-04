import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location('benchmark', Path(__file__).with_name('image-performance.py'))
benchmark = importlib.util.module_from_spec(spec)
spec.loader.exec_module(benchmark)

class BaselineTests(unittest.TestCase):
    def report(self, value=100):
        return dict(schema=1, environment='test', fixtures={'image': 'sha256'},
                    samplesMilliseconds={f'image.{stage}{suffix}': [value] * (1 if suffix else 5)
                                         for stage in ('load', 'ocr', 'liveText')
                                         for suffix in ('', '.first')})

    def test_stable_measurements_pass(self):
        self.assertEqual(benchmark.compare(self.report(), self.report(120)), [])

    def test_regression_fails(self):
        self.assertTrue(benchmark.compare(self.report(), self.report(140)))

    def test_changed_fixture_fails(self):
        current = self.report()
        current['fixtures'] = {}
        self.assertTrue(benchmark.compare(self.report(), current))

    def test_missing_and_invalid_samples_fail(self):
        for samples in ({}, {'image.ocr': [0] * 5}, {'image.ocr': [100]}, {'image.ocr': [float('nan')] * 5},
                        {'image.ocr': [float('inf')] * 5}):
            current = self.report()
            current['samplesMilliseconds'] = samples
            self.assertTrue(benchmark.compare(self.report(), current))

    def test_nonfinite_samples_fail_in_complete_report(self):
        for value in (float('nan'), float('inf'), -1, 0):
            with self.subTest(value=value):
                current = self.report()
                current['samplesMilliseconds']['image.ocr'] = [value] * 5
                self.assertIn('image.ocr: invalid samples', benchmark.compare(self.report(), current))

if __name__ == '__main__':
    unittest.main()
