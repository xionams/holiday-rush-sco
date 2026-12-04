import type { Action, Severity } from "../types";
import { Card, DashboardLink, Empty, Pill, type Tone } from "./Card";
import { dateTimeUtc } from "../format";
import type { FollowUp } from "../followUps";

const RANK: Record<Severity, number> = { high: 0, medium: 1, low: 2 };
const TONE: Record<Severity, Tone> = { high: "red", medium: "amber", low: "neutral" };

interface Props {
  actions: Action[];
  followUps: FollowUp[];
  issuesLink: string | null;
  dashboardLink: string | null;
}

/** Open SCO issues, most severe first (the API's order, kept stable within a severity), then follow-ups read off the data. */
export function Actions({ actions, followUps, issuesLink, dashboardLink }: Props) {
  const sorted = [...actions].sort((a, b) => (RANK[a.severity] ?? 3) - (RANK[b.severity] ?? 3));
  return (
    <Card
      id="actions"
      title="Today's actions"
      hint="Open issues in SCO, most severe first"
      className="card-actions"
      aside={<span className="count">{sorted.length}</span>}
      footer={
        <>
          {issuesLink && (
            <a className="more" href={issuesLink}>
              All issues <span aria-hidden="true">↗</span>
            </a>
          )}
          <DashboardLink href={dashboardLink} />
        </>
      }
    >
      {sorted.length === 0 ? (
        <Empty>Nothing needs action today. No open issues.</Empty>
      ) : (
        <ul className="rows actions" aria-label="Open issues">
          {sorted.map((a) => (
            <li key={a.issueId} className={`action sev-${a.severity}`}>
              <Pill tone={TONE[a.severity] ?? "neutral"}>{a.severity}</Pill>
              <div className="action-main">
                <a className="action-title" href={a.link} target="_blank" rel="noopener" title="Issue record (JSON)">
                  {a.title}
                </a>
                <div className="meta">
                  <span>{a.issueId}</span>
                  <span>opened {dateTimeUtc(a.createdAt)}</span>
                  {a.isDemo && <span className="tag tag-demo">demo episode</span>}
                </div>
              </div>
            </li>
          ))}
        </ul>
      )}
      {followUps.length > 0 && (
        <>
          <h3 id="actions-followups" className="followups-title">
            Also on the list
          </h3>
          <ul className="rows followups" aria-labelledby="actions-followups">
            {followUps.map((f) => (
              <li key={f.text}>
                <a href={f.href}>{f.text}</a>
              </li>
            ))}
          </ul>
        </>
      )}
    </Card>
  );
}
