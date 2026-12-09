"""GameConfig validation and asset registration in isolated workspaces."""
import hashlib
import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
SCRIPTS = ROOT / 'Skills/implement-game/scripts'


class ConfigTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='json-config-test-')
        self.root = Path(self.temp.name)
        self.project = self.root / 'selected project'
        self.project.mkdir()
        (self.project / 'pubspec.yaml').write_text('name: test_workspace\nworkspace:\n  - packages/GameConfig\n')
        shutil.copytree(ROOT / 'Templates/project/packages/GameConfig', self.project / 'packages/GameConfig')
        self.source = self.project / 'packages/GameConfig/assets/configs'

    def tearDown(self):
        self.temp.cleanup()

    def prepare(self):
        return subprocess.run([sys.executable, '-B', str(SCRIPTS / 'prepare_config.py'), '--project', str(self.project)],
                              cwd=self.root, capture_output=True, text=True)

    def write(self, name, value):
        path = self.source / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(value, ensure_ascii=False), encoding='utf-8')
        return path

    def snapshot(self, path):
        return {str(p.relative_to(path)): hashlib.sha256(p.read_bytes()).hexdigest()
                for p in path.rglob('*') if p.is_file()}

    def test_prepare_accepts_legacy_game_config_at_workspace_root(self):
        legacy = self.project / 'GameConfig'
        (self.project / 'packages/GameConfig').rename(legacy)
        workspace = self.project / 'pubspec.yaml'
        workspace.write_text(workspace.read_text().replace('  - packages/GameConfig\n',
                                                           '  - GameConfig\n'))
        self.source = legacy / 'assets/configs'
        self.write('levels/one.json', {'level': 1})

        result = self.prepare()

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('    - assets/configs/levels/\n', (legacy / 'pubspec.yaml').read_text())

    def test_empty_and_nested_sources_and_removed_directories(self):
        self.assertEqual(self.prepare().returncode, 0)
        source = self.write('levels/one.json', [{'id': 1, 'name': '第一关'}])
        self.write('game.json', {'enabled': True})
        before = self.snapshot(self.source)
        result = self.prepare()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(before, self.snapshot(self.source))
        manifest = self.project / 'packages/GameConfig/pubspec.yaml'
        self.assertIn('    - assets/configs/levels/\n', manifest.read_text())
        source.unlink()
        self.assertEqual(self.prepare().returncode, 0)
        self.assertNotIn('assets/configs/levels/', manifest.read_text())
        self.assertFalse((self.project / 'packages/GameConfig/lib/gen').exists())
        self.assertFalse((self.source / '_manifest.json').exists())

    def test_invalid_json_and_duplicate_keys_do_not_change_assets_or_pubspec(self):
        path = self.source / 'bad.json'
        for content in ['{bad', '{"id":1,"id":2}', '{"nested":{"a":1,"a":2}}', '{"x":NaN}', '{"x":1e999}', 'null', '123', '"text"']:
            with self.subTest(content=content):
                path.write_text(content)
                before = self.snapshot(self.project)
                result = self.prepare()
                self.assertNotEqual(result.returncode, 0)
                self.assertIn('bad.json', result.stderr)
                self.assertEqual(before, self.snapshot(self.project))

    def test_bad_paths_and_symlinks_are_rejected(self):
        for name in ['bad name.json', 'upper.JSON']:
            path = self.write(name, {})
            self.assertNotEqual(self.prepare().returncode, 0)
            path.unlink()
        link = self.source / 'linked.json'
        link.symlink_to(self.project / 'pubspec.yaml')
        self.assertNotEqual(self.prepare().returncode, 0)

    def test_missing_directory_and_bad_markers_fail(self):
        shutil.rmtree(self.source)
        self.assertNotEqual(self.prepare().returncode, 0)
        self.source.mkdir()
        path = self.project / 'packages/GameConfig/pubspec.yaml'
        path.write_text(path.read_text().replace('BEGIN CONFIG ASSETS', 'BROKEN'))
        before = path.read_bytes()
        self.assertNotEqual(self.prepare().returncode, 0)
        self.assertEqual(path.read_bytes(), before)

    def test_projects_are_independent_and_json_is_not_rebranded(self):
        other = self.root / 'another project'
        shutil.copytree(self.project, other)
        self.write('game.json', {'title': 'game_app', 'active': True})
        before = self.snapshot(other)
        self.assertEqual(self.prepare().returncode, 0)
        self.assertEqual(before, self.snapshot(other))
        self.assertEqual(json.loads((self.source / 'game.json').read_text())['title'], 'game_app')


if __name__ == '__main__':
    unittest.main()
