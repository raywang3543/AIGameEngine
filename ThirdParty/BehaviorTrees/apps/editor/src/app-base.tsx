import { lazy, Suspense, useCallback, useEffect, useState } from 'react';
import { BrowserRouter, Navigate, Route, Routes, useLocation } from 'react-router-dom';
import { useProjectStore } from './stores/useProjectStore';
import { useTheme } from './lib/theme';
import { Toaster } from 'sonner';
import AppLayout from './components/layouts/app-layout';
import { DialogHost } from './components/dialog-host';
import DeepLinkLoader from './components/deep-link-loader';
import ProductAnalyticsTracker from './components/analytics/product-analytics-tracker';
import WhatsNewNotice from './components/whats-new-notice';

// Load each page and its dependencies when first visited.
const EditorPage = lazy(() => import('./pages/editor/editor-page'));
const ProjectsPage = lazy(() => import('./pages/projects/projects-page'));
const SettingsPage = lazy(() => import('./pages/settings/settings-page'));
const PrivacyPage = lazy(() => import('./pages/privacy/privacy-page'));
const TermsPage = lazy(() => import('./pages/terms/terms-page'));
const ChangelogPage = lazy(() => import('./pages/changelog/changelog-page'));

import './index.css';

function EditorRedirect() {
	const { search, hash } = useLocation();
	return <Navigate to={{ pathname: '/editor', search, hash }} replace />;
}

function App() {
	const restoreLastProject = useProjectStore((state) => state.restoreLastProject);
	const [ready, setReady] = useState(false);
	const completeStartup = useCallback(() => setReady(true), []);

	// Reopen the last project on startup, like the old editor's recents
	useEffect(() => {
		restoreLastProject();
	}, [restoreLastProject]);

	// Theme is applied before first paint by the inline script in index.html;
	// useTheme only keeps it in sync with OS and cross-tab changes.
	const { resolved } = useTheme();

	return (
		<BrowserRouter>
			<Toaster position="bottom-right" theme={resolved} />
			<DialogHost />
			<DeepLinkLoader onStartupComplete={completeStartup} />
			<ProductAnalyticsTracker />
			<WhatsNewNotice />
			<AppLayout>
				<Suspense fallback={null}>
					<Routes>
						<Route path="/" element={<EditorRedirect />} />
						<Route path="/home" element={<EditorRedirect />} />
						<Route path="/learn/*" element={<EditorRedirect />} />
						<Route path="/pricing" element={<EditorRedirect />} />
						<Route path="/editor" element={ready ? <EditorPage /> : null} />
						<Route path="/projects" element={<ProjectsPage />} />
						<Route path="/settings" element={<SettingsPage />} />
						<Route path="/privacy" element={<PrivacyPage />} />
						<Route path="/terms" element={<TermsPage />} />
						<Route path="/changelog" element={<ChangelogPage />} />
					</Routes>
				</Suspense>
			</AppLayout>
		</BrowserRouter>
	);
}

export default App;
