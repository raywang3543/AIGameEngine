import { createRequire, registerHooks } from 'node:module';
import { fileURLToPath } from 'node:url';

const cliPackage = new URL('../packages/cli/package.json', import.meta.url);
const requireFromCli = createRequire(cliPackage);
const { build } = requireFromCli('esbuild');
const { serveStdio } = requireFromCli('@modelcontextprotocol/server/stdio');
const pkg = requireFromCli('./package.json');

const { outputFiles } = await build({
	absWorkingDir: fileURLToPath(new URL('.', cliPackage)),
	entryPoints: ['src/mcp.ts'],
	bundle: true,
	write: false,
	platform: 'node',
	format: 'esm',
	external: Object.keys(pkg.dependencies),
	define: { __VERSION__: JSON.stringify(pkg.version) },
});

// Load the in-memory bundle from this package so Node resolves its external dependencies here.
const entryUrl = new URL('mcp.generated.mjs', cliPackage).href;
const hooks = registerHooks({
	resolve: (specifier, context, next) => specifier === entryUrl
		? { url: entryUrl, shortCircuit: true }
		: next(specifier, context),
	load: (url, context, next) => url === entryUrl
		? { format: 'module', source: outputFiles[0].text, shortCircuit: true }
		: next(url, context),
});

try {
	const { createMcpServer } = await import(entryUrl);
	serveStdio(createMcpServer);
} finally {
	hooks.deregister();
}
