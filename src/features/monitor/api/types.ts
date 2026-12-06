export type MonitorState = 'up' | 'slow' | 'down' | 'blocked';

export interface MonitorCheck {
  checked_at: string;
  state: MonitorState;
  http_status: number | null;
  response_ms: number | null;
  error: string | null;
}

export interface MonitorIncident {
  id: number;
  started_at: string;
  resolved_at: string | null;
  error: string | null;
  http_status: number | null;
}

/** What the LevelUp Bot knows about one site (public.site_monitor_status). */
export interface SiteHealth {
  domain: string | null;
  tag_last_seen_at: string | null;
  last: MonitorCheck | null;
  ssl_days_left: number | null;
  uptime_24h: number | null;
  uptime_7d: number | null;
  uptime_30d: number | null;
  avg_ms_24h: number | null;
  checks_24h: number;
  hours: { hour: string; avg_ms: number | null; down: number; checks: number }[];
  incidents: MonitorIncident[];
}
