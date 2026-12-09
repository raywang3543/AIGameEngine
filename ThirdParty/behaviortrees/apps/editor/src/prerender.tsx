import type { ReactNode } from 'react';
import { renderToString } from 'react-dom/server';
import { MemoryRouter } from 'react-router-dom';
import ChangelogPage from './pages/changelog/changelog-page';
import PrivacyPage from './pages/privacy/privacy-page';
import TermsPage from './pages/terms/terms-page';

// Build-time HTML for the public pages, so crawlers and AI agents that don't
// run JavaScript get the content instead of an empty #root. Browsers that do
// run it hide this markup (see index.html) and React renders the real page.

export type PrerenderRoute = {
	path: string;
	file: string;
	title: string;
	description: string;
	element: ReactNode;
};

export const ROUTES: PrerenderRoute[] = [
	{
		path: '/changelog',
		file: 'changelog.html',
		title: "What's New - Behavior Tree Editor",
		description: 'Recent changes to the behaviortrees.com behavior tree editor.',
		element: <ChangelogPage />,
	},
	{
		path: '/privacy',
		file: 'privacy.html',
		title: 'Privacy Notice - Behavior Tree Editor',
		description: 'How behaviortrees.com handles projects, analytics and account data.',
		element: <PrivacyPage />,
	},
	{
		path: '/terms',
		file: 'terms.html',
		title: 'Terms of Service - Behavior Tree Editor',
		description: 'Terms for using behaviortrees.com, its MCP server and the behaviortrees command-line tool.',
		element: <TermsPage />,
	},
];

const NAV = [
	{ href: '/editor', label: 'Editor' },
	{ href: '/projects', label: 'Projects' },
	{ href: '/changelog', label: 'Changelog' },
];

export const renderRoute = (route: PrerenderRoute): string =>
	renderToString(
		<MemoryRouter initialEntries={[route.path]}>
			<div data-prerender="">
				<header>
					<nav aria-label="Main">
						<ul>
							{NAV.map((link) => (
								<li key={link.href}>
									<a href={link.href}>{link.label}</a>
								</li>
							))}
						</ul>
					</nav>
				</header>
				<main>{route.element}</main>
				<footer>
					<p>
						Open source on{' '}
						<a href="https://github.com/behaviortrees/behaviortrees">GitHub</a>.
					</p>
				</footer>
			</div>
		</MemoryRouter>
	);
