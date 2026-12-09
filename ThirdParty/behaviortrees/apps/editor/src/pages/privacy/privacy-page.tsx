const PrivacyPage: React.FC = () => (
  <article className="mx-auto max-w-3xl">
    <div className="kicker mb-3 text-accent-soft">Privacy</div>
    <h1 className="text-4xl font-medium tracking-[-0.02em]">Privacy notice</h1>
    <p className="mt-4 text-sm text-faint">Last updated December 9, 2026</p>

    <div className="mt-10 space-y-8 text-muted">
      <section>
        <h2 className="mb-2 text-xl font-medium text-fg">Projects</h2>
        <p>
          Projects stay in your browser&apos;s local storage. There are no accounts, and
          project data is never uploaded.
        </p>
      </section>

      <section>
        <h2 className="mb-2 text-xl font-medium text-fg">Product analytics</h2>
        <p>
          We use PostHog for aggregate website traffic, product events, retention,
          feedback surveys, and masked session replay. PostHog stores a
          first-party identifier in local storage so we can understand repeat usage. We
          do not intentionally send project names, node names, tree contents, email
          addresses, or free-form project data in product events.
        </p>
      </section>

      <section>
        <h2 className="mb-2 text-xl font-medium text-fg">Shared tree links</h2>
        <p>
          A link made with Copy link carries the tree inside the part of the URL after
          the #, which browsers don&apos;t send to servers. Opening one loads the tree in
          your browser and removes it from the address bar. We don&apos;t receive or store
          the tree, and it isn&apos;t sent to analytics.
        </p>
      </section>

      <section>
        <h2 className="mb-2 text-xl font-medium text-fg">Command-line tool and MCP server</h2>
        <p>
          The behaviortrees command-line tool and its MCP server run on your computer and
          only contact this site when you ask it for guides.
        </p>
      </section>

      <section>
        <h2 className="mb-2 text-xl font-medium text-fg">Your choices</h2>
        <p>
          Clearing this site&apos;s browser storage removes local projects and the
          anonymous analytics identifier from that browser. To report a problem, use the
          Feedback button in the application or open an issue at
          github.com/behaviortrees/behaviortrees.
        </p>
      </section>
    </div>
  </article>
);

export default PrivacyPage;
