"""Shared, dependency-free JSON source validation for config tools."""
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
NAME = re.compile(r'[a-zA-Z0-9_-]+(?:/[a-zA-Z0-9_-]+)*')
START = '    # BEGIN CONFIG ASSETS'
END = '    # END CONFIG ASSETS'


def reject_constant(value):
    raise ValueError(f'Non-finite number is not valid JSON: {value}')


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f'Duplicate JSON key: {key}')
        result[key] = value
    return result


def parse_config(text):
    value = json.loads(text, object_pairs_hook=unique_object, parse_constant=reject_constant)
    # Reject finite-looking numbers that overflow to infinity (e.g. 1e999).
    json.dumps(value, allow_nan=False)
    if not isinstance(value, (dict, list)):
        raise ValueError('Configuration root must be an object or array')
    return value


def read_json(path):
    try:
        return parse_config(path.read_text(encoding='utf-8-sig'))
    except (ValueError, UnicodeError) as error:
        raise ValueError(f'{path}: {error}') from error


def config_name(relative, seen):
    name = relative[:-5]
    if not relative.endswith('.json') or not NAME.fullmatch(name):
        raise ValueError(f'Use .json and letters, digits, underscores or hyphens in paths: {relative}')
    if name.casefold() in seen:
        raise ValueError(f'Duplicate configuration path (ignoring case): {name}')
    seen.add(name.casefold())
    return name


def read_sources(source):
    """Return (relative name without extension, path, data), preserving input files."""
    if source.is_symlink():
        raise ValueError(f'Configuration source must not be a symlink: {source}')
    if source.is_file():
        if source.suffix != '.json':
            raise ValueError(f'Expected a .json file: {source}')
        paths = [source]
        base = source.parent
    elif source.is_dir():
        entries = sorted(source.rglob('*'))
        if any(path.is_symlink() for path in entries):
            raise ValueError(f'Configuration directory contains a symlink: {source}')
        paths = [path for path in entries if path.is_file() and path.suffix.lower() == '.json']
        base = source
    else:
        raise ValueError(f'Missing JSON configuration source: {source}')
    result, names = [], set()
    for path in paths:
        name = config_name(path.relative_to(base).as_posix(), names)
        result.append((name, path, read_json(path)))
    return result


def config_directory(project):
    project = project.resolve()
    config = project / 'packages/GameConfig'
    if not config.exists() and not config.is_symlink():
        config = project / 'GameConfig'
    elif config.parent.is_symlink():
        raise ValueError(f'Package directory must not be a symlink: {config.parent}')
    if config.is_symlink() or not config.is_dir():
        raise ValueError(f'Missing or invalid GameConfig package in {project}')
    if not (project / 'pubspec.yaml').is_file() or not (config / 'pubspec.yaml').is_file():
        raise ValueError('A Flutter workspace and GameConfig/pubspec.yaml are required')
    assets = config / 'assets'
    if assets.is_symlink():
        raise ValueError(f'Configuration assets must not be a symlink: {assets}')
    return config / 'assets/configs'
