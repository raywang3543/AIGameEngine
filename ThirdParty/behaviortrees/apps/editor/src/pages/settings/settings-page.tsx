import React, { useState } from 'react';
import { Button } from '../../components/ui/button';
import { useProjectStore } from '../../stores/useProjectStore';
import { getThemePreference, setThemePreference, type ThemePreference } from '../../lib/theme';
import type { Project } from '../../types';
import { toast } from 'sonner';

interface ThemeOption {
  id: string;
  name: string;
}

interface ToggleProps {
  checked: boolean;
  onChange: (checked: boolean) => void;
  label: string;
}

const Toggle: React.FC<ToggleProps> = ({ checked, onChange, label }) => (
  <button
    type="button"
    role="switch"
    aria-checked={checked}
    aria-label={label}
    onClick={() => onChange(!checked)}
    className={`relative inline-block w-12 h-6 rounded-full cursor-pointer transition-colors ${
      checked ? 'bg-accent' : 'bg-border'
    }`}
  >
    <span
      className={`absolute transition-all duration-200 top-1 w-4 h-4 rounded-full bg-knob ${
        checked ? 'left-7' : 'left-1'
      }`}
    />
  </button>
);

const ProjectDetails = ({ project }: { project: Project }) => {
  const renameProject = useProjectStore(state => state.renameProject);
  const [draft, setDraft] = useState<Partial<{ name: string; description: string }>>({});
  const name = draft.name ?? project.name;
  const description = draft.description ?? project.description ?? '';
  const changed = name.trim() !== project.name || description !== (project.description ?? '');
  const canSave = Boolean(name.trim()) && changed;

  const saveDetails = (event: React.FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (!canSave) return;
    if (!renameProject(name, description)) {
      toast.error('Could not save project details');
      return;
    }
    setDraft({});
    toast.success('Project details saved');
  };

  return (
    <section className="card">
      <h2 className="text-xl font-medium mb-4">Current Project</h2>
      <form className="space-y-4" onSubmit={saveDetails}>
        <div>
          <label htmlFor="settings-project-name" className="block text-sm font-medium mb-1">Project Name</label>
          <input
            id="settings-project-name"
            type="text"
            required
            value={name}
            onChange={(event) => setDraft({ ...draft, name: event.target.value })}
          />
        </div>
        <div>
          <label htmlFor="settings-project-description" className="block text-sm font-medium mb-1">Description</label>
          <textarea
            id="settings-project-description"
            rows={3}
            value={description}
            onChange={(event) => setDraft({ ...draft, description: event.target.value })}
          />
        </div>
        <div>
          <div className="block text-sm font-medium mb-1">Project ID</div>
          <div className="px-4 py-2 border border-border rounded-md bg-inset font-mono text-sm text-muted">
            {project.id}
          </div>
        </div>
        <div className="flex justify-end">
          <Button type="submit" disabled={!canSave}>Save Changes</Button>
        </div>
      </form>
    </section>
  );
};

const SettingsPage: React.FC = () => {
  const project = useProjectStore(state => state.project);
  const [theme, setTheme] = useState<string>(() => getThemePreference());
  const [autoSave, setAutoSave] = useState(() => localStorage.getItem('bt-auto-save') === 'true');
  const [showGrid, setShowGrid] = useState(() => localStorage.getItem('bt-show-grid') !== 'false');

  const themeOptions: ThemeOption[] = [
    { id: 'light', name: 'Light' },
    { id: 'dark', name: 'Dark' },
    { id: 'system', name: 'System' }
  ];

  const handleThemeChange = (newTheme: string) => {
    setTheme(newTheme);
    setThemePreference(newTheme as ThemePreference);
    toast.success(`Theme changed to ${newTheme}`);
  };

  const handleAutoSaveChange = (enabled: boolean) => {
    setAutoSave(enabled);
    localStorage.setItem('bt-auto-save', String(enabled));
    toast.success(`Auto-save ${enabled ? 'enabled' : 'disabled'}`);
  };

  const handleShowGridChange = (enabled: boolean) => {
    setShowGrid(enabled);
    localStorage.setItem('bt-show-grid', String(enabled));
    toast.success(`Grid display ${enabled ? 'enabled' : 'disabled'}`);
  };

  // Note: In a full app, there would be more settings here

  return (
    <div className="max-w-3xl mx-auto">
      <h1 className="text-3xl font-medium mb-8">Settings</h1>

      <div className="space-y-10">
        {/* Appearance Settings */}
        <section className="card">
          <h2 className="text-xl font-medium mb-4">Appearance</h2>

          <div className="space-y-4">
            <div>
              <label className="block text-sm font-medium mb-2">Theme</label>
              <div className="flex space-x-2">
                {themeOptions.map(option => (
                  <Button
                    key={option.id}
                    variant={theme === option.id ? "default" : "outline"}
                    onClick={() => handleThemeChange(option.id)}
                    className="min-w-24"
                  >
                    {option.name}
                  </Button>
                ))}
              </div>
            </div>
          </div>
        </section>

        {/* Editor Settings */}
        <section className="card">
          <h2 className="text-xl font-medium mb-4">Editor</h2>

          <div className="space-y-4">
            <div className="flex items-center justify-between">
              <label className="text-sm font-medium">Auto-save projects</label>
              <Toggle
                checked={autoSave}
                onChange={handleAutoSaveChange}
                label="Auto-save projects"
              />
            </div>

            <div className="flex items-center justify-between">
              <label className="text-sm font-medium">Show grid in editor</label>
              <Toggle
                checked={showGrid}
                onChange={handleShowGridChange}
                label="Show grid in editor"
              />
            </div>
          </div>
        </section>

        {project && <ProjectDetails key={project.id} project={project} />}
      </div>
    </div>
  );
};

export default SettingsPage;
