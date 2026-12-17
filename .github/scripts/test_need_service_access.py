import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location('need_service_access',
                                              Path(__file__).with_name('check-need-service-access.py'))
check = importlib.util.module_from_spec(spec)
spec.loader.exec_module(check)


class NeedServiceAccessTests(unittest.TestCase):
    def test_repository_passes(self):
        self.assertEqual(check.main(), 0)

    def test_internal_call_on_a_need_service_fails(self):
        text = 'let service: NeedService\nfunc f() { try service.write { _ in } }\n'
        self.assertEqual(check.violations('Shopping/Views/X.swift', text),
                         ['Shopping/Views/X.swift:2: service.write is internal to NeedService'])
        text = 'let needs = NeedService(persistence: p)\nlet p = needs?.persistence\n'
        self.assertEqual(len(check.violations('ShoppingTests/XTests.swift', text)), 1)

    def test_need_service_files_and_other_services_pass(self):
        text = 'let service: NeedService\nfunc f() { try service.write { _ in } }\n'
        self.assertEqual(check.violations('Shopping/Persistence/NeedService+Records.swift', text), [])
        text = 'let service: PersonalCartService\nlet p = service.persistence\n'
        self.assertEqual(check.violations('Shopping/Persistence/PersonalCartService.swift', text), [])
        text = 'let service: NeedService\ntry service.addOneTimeNeed(title: "Milk", listID: id)\n'
        self.assertEqual(check.violations('Shopping/Views/X.swift', text), [])

    def test_extensions_outside_the_service_files(self):
        self.assertEqual(len(check.violations('Shopping/Views/X.swift', 'extension NeedService {\n}\n')), 1)
        helper = 'extension NeedService {\n    func add() throws { try addOneTimeNeed(title: "A", listID: id) }\n}\n'
        self.assertEqual(check.violations('ShoppingTests/XTests.swift', helper), [])
        bypass = 'extension NeedService {\n    func add() throws { try write { _ in } }\n}\n'
        self.assertEqual(check.violations('ShoppingTests/XTests.swift', bypass),
                         ['ShoppingTests/XTests.swift:2: write is internal to NeedService'])


if __name__ == '__main__':
    unittest.main()
