import type { ReactNode } from "react";

interface Props {
  id: string;
  title: string;
  /** One short line under the title: what the section answers. */
  hint?: string;
  /** Right side of the header, e.g. a count or a live tag. */
  aside?: ReactNode;
  footer?: ReactNode;
  className?: string;
  children: ReactNode;
}

/** A titled section: a landmark region named by its heading. */
export function Card({ id, title, hint, aside, footer, className, children }: Props) {
  const headingId = `${id}-title`;
  return (
    <section id={id} className={`card ${className ?? ""}`} aria-labelledby={headingId}>
      <header className="card-head">
        <div>
          <h2 id={headingId}>{title}</h2>
          {hint && <p className="hint">{hint}</p>}
        </div>
        {aside && <div className="card-aside">{aside}</div>}
      </header>
      <div className="card-body">{children}</div>
      {footer && <footer className="card-foot">{footer}</footer>}
    </section>
  );
}

export function Empty({ children }: { children: ReactNode }) {
  return <p className="empty">{children}</p>;
}

/** Link to the SCO warehouse dashboard, which asks for an SCO login. */
export function DashboardLink({ href, label = "Warehouse dashboard" }: { href: string | null; label?: string }) {
  if (!href) return null;
  return (
    <a className="more" href={href} target="_blank" rel="noopener" title="Opens the SCO BI dashboard in a new tab (login: superuser)">
      {label} <span aria-hidden="true">↗</span>
      <span className="login-note">SCO login: superuser</span>
    </a>
  );
}

export type Tone = "red" | "amber" | "green" | "neutral";

/** A status label: coloured, and always readable as text. */
export function Pill({ tone, children, title }: { tone: Tone; children: ReactNode; title?: string }) {
  return (
    <span className={`pill pill-${tone}`} title={title}>
      {children}
    </span>
  );
}
