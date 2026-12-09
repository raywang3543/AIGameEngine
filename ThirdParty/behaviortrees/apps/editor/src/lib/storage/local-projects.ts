import { B3Project } from '../behavior/b3';

// Every localStorage touch for project data goes through this module.

const PROJECT_KEY_PREFIX = 'bt-project-';
const CURRENT_PROJECT_KEY = 'bt-current-project';

const storage = (): Storage | null =>
  typeof localStorage === 'undefined' ? null : localStorage;

export function listLocalProjects(): B3Project[] {
  const store = storage();
  if (!store) return [];

  const projects: B3Project[] = [];
  for (let i = 0; i < store.length; i++) {
    const key = store.key(i);
    if (!key || !key.startsWith(PROJECT_KEY_PREFIX)) continue;
    try {
      const parsed = JSON.parse(store.getItem(key) ?? '') as B3Project;
      if (parsed && typeof parsed === 'object') {
        // Older saves may predate the id field; the key is authoritative
        parsed.id = parsed.id ?? key.slice(PROJECT_KEY_PREFIX.length);
        projects.push(parsed);
      }
    } catch (error) {
      console.error('Error parsing project from localStorage:', error);
    }
  }
  return projects;
}

export function readLocalProject(id: string): B3Project | null {
  const raw = storage()?.getItem(`${PROJECT_KEY_PREFIX}${id}`);
  if (!raw) return null;
  try {
    return JSON.parse(raw) as B3Project;
  } catch (error) {
    console.error('Error parsing project from localStorage:', error);
    return null;
  }
}

export function writeLocalProject(project: B3Project): void {
  const store = storage();
  if (!store || !project.id) return;
  store.setItem(`${PROJECT_KEY_PREFIX}${project.id}`, JSON.stringify(project));
}

export function removeLocalProject(id: string): void {
  storage()?.removeItem(`${PROJECT_KEY_PREFIX}${id}`);
}

export function getCurrentProjectId(): string | null {
  return storage()?.getItem(CURRENT_PROJECT_KEY) ?? null;
}

export function setCurrentProjectId(id: string): void {
  storage()?.setItem(CURRENT_PROJECT_KEY, id);
}

export function clearCurrentProjectId(): void {
  storage()?.removeItem(CURRENT_PROJECT_KEY);
}
