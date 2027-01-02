import type { NavGroup, NavItem } from '@/types';

/**
 * Navigation configuration with RBAC support
 *
 * Used by the sidebar and the Cmd+K bar. `access` controls visibility (UX only;
 * Row Level Security enforces the real rules):
 *
 * - `requireOrg` / `requireWebsite`: an active organization / website is needed
 * - `role`: minimum organization role (viewer < editor < admin < owner)
 * - `feature`: website_features key(s) that must be enabled on the active website
 * - `data`: also shown when the website already has rows of that kind
 *   (`site_capabilities().counts`), so whatever a site stores is reachable
 * - `platformAdmin`: LevelUp staff only
 * - `whenLocked`: still shown while the organization must sign its contract or
 *   finish required tasks (everything else is hidden, and the proxy redirects)
 * - `hasContracts`: only once LevelUp sent the organization a contract
 *
 * `label` / `title` are keys of the `nav.groups` / `nav.items` messages (see
 * docs/i18n.md). LevelUp staff work lives in HQ (levelupbonte-ai/leveldashbord),
 * never in this dashboard.
 */
/** Workspace and account groups, the same in both layouts. */
const SHARED_GROUPS: NavGroup[] = [
  {
    label: 'overview',
    items: [
      {
        title: 'organizations',
        url: '/dashboard/workspaces',
        icon: 'workspace',
        isActive: false,
        items: []
      },
      {
        title: 'teamAccess',
        url: '/dashboard/workspaces/team',
        icon: 'teams',
        isActive: false,
        items: [],
        access: { requireOrg: true }
      },
      {
        title: 'chat',
        url: '/dashboard/chat',
        icon: 'chat',
        shortcut: ['c', 'c'],
        isActive: false,
        items: [],
        access: { requireOrg: true },
        badge: 'chatUnread'
      }
    ]
  },
  {
    label: '',
    items: [
      {
        title: 'account',
        url: '#',
        icon: 'account',
        isActive: true,
        access: { whenLocked: true },
        items: [
          {
            title: 'contract',
            url: '/dashboard/contract',
            icon: 'contract',
            access: { requireOrg: true, hasContracts: true, whenLocked: true }
          },
          {
            title: 'profile',
            url: '/dashboard/profile',
            icon: 'profile',
            shortcut: ['m', 'm'],
            access: { whenLocked: true }
          },
          {
            title: 'billing',
            url: '/dashboard/billing',
            icon: 'billing',
            shortcut: ['b', 'b'],
            // Owners and admins see the money; members reach their plan from limit notices.
            access: { requireOrg: true, role: 'admin' }
          },
          {
            title: 'home',
            shortcut: ['l', 'l'],
            url: '/',
            icon: 'login'
          }
        ]
      }
    ]
  }
];

/** Dona (the visitor assistant on the client's site) in one place, in both layouts. */
const DONA_SECTION: NavItem = {
  // Visitor Dona only (she talks to the site's visitors). The owner's own
  // assistant is a header button, so the two are never confused.
  title: 'donaHub',
  url: '#',
  icon: 'chat',
  isActive: false,
  access: { requireWebsite: true },
  items: [
    { title: 'dona', url: '/dashboard/site/dona', icon: 'chat' },
    // Dona's brain level (Rapide / Équilibré / Expert), capped by the plan.
    { title: 'ai', url: '/dashboard/site/ai', icon: 'brain' },
    // AI consumption (messages, assistant) is on the billing page, for owners and admins.
    {
      title: 'aiUsage',
      url: '/dashboard/billing#usage',
      icon: 'chartBar',
      access: { requireOrg: true, role: 'admin' }
    }
  ]
};

export const navGroups: NavGroup[] = [
  {
    // Grouped like Cloudflare / Stripe: a few top entries, each section folds open.
    // Every page keeps its own access rules; an empty section is hidden.
    label: 'mySite',
    items: [
      {
        title: 'siteOverview',
        url: '/dashboard/site',
        icon: 'dashboard',
        isActive: false,
        shortcut: ['s', 's'],
        items: [],
        access: { requireWebsite: true }
      },
      {
        title: 'analytics',
        url: '/dashboard/site/analytics',
        icon: 'chartLine',
        isActive: false,
        shortcut: ['a', 'a'],
        items: [],
        access: { requireWebsite: true }
      },
      {
        // Everything that comes from the site's customers.
        title: 'customers',
        url: '#',
        icon: 'teams',
        isActive: false,
        access: { requireWebsite: true },
        items: [
          {
            title: 'appointments',
            url: '/dashboard/site/appointments',
            icon: 'calendar',
            access: { feature: 'bookings', data: 'appointments' }
          },
          {
            title: 'requests',
            url: '/dashboard/site/requests',
            icon: 'inbox',
            shortcut: ['f', 'f']
          },
          {
            title: 'waitlist',
            url: '/dashboard/site/waitlist',
            icon: 'hourglass',
            access: { feature: 'waitlist', data: 'waitlist' }
          },
          {
            title: 'payments',
            url: '/dashboard/site/payments',
            icon: 'creditCard',
            shortcut: ['p', 'p'],
            access: { feature: 'payments', data: 'payments' }
          },
          {
            title: 'clientPortal',
            url: '/dashboard/site/client-portal',
            icon: 'lock',
            access: { role: 'editor', feature: 'client_portal' }
          },
          {
            title: 'projectRequests',
            url: '/dashboard/site/project-requests',
            icon: 'briefcase',
            access: { feature: 'project_requests' }
          }
        ]
      },
      {
        title: 'content',
        url: '#',
        icon: 'listDetails',
        isActive: false,
        access: { requireWebsite: true },
        items: [
          {
            title: 'services',
            url: '/dashboard/site/services',
            icon: 'scissors',
            access: { feature: 'services', data: 'services' }
          },
          {
            title: 'team',
            url: '/dashboard/site/team',
            icon: 'teams',
            access: { feature: 'team', data: 'team' }
          },
          {
            title: 'gallery',
            url: '/dashboard/site/gallery',
            icon: 'photo',
            access: { feature: 'gallery', data: 'gallery' }
          },
          {
            title: 'reviews',
            url: '/dashboard/site/reviews',
            icon: 'star',
            access: { feature: 'reviews', data: 'reviews' }
          },
          {
            title: 'announcements',
            url: '/dashboard/site/announcements',
            icon: 'speakerphone',
            access: { feature: ['announcements', 'promotions', 'blog'], data: 'announcements' }
          },
          { title: 'faq', url: '/dashboard/site/faq', icon: 'help' },
          // Forms LevelUp hosts for the site (built here, answers in Requests).
          { title: 'forms', url: '/dashboard/site/forms', icon: 'forms' },
          { title: 'media', url: '/dashboard/site/media', icon: 'media' },
          {
            title: 'showcaseTemplates',
            url: '/dashboard/site/templates',
            icon: 'template',
            access: { feature: 'showcase_cms', data: 'templates' }
          },
          {
            title: 'showcaseCaseStudies',
            url: '/dashboard/site/case-studies',
            icon: 'briefcase',
            access: { feature: 'showcase_cms', data: 'case-studies' }
          },
          {
            title: 'showcaseSections',
            url: '/dashboard/site/page-sections',
            icon: 'layoutRows',
            access: { feature: 'showcase_cms', data: 'page-sections' }
          }
        ]
      },
      DONA_SECTION,
      {
        title: 'marketing',
        url: '#',
        icon: 'speakerphone',
        isActive: false,
        access: { requireWebsite: true },
        items: [
          // Contacts are visible to every member (masked for viewers); editors draft,
          // owners and admins send. The database enforces each role.
          { title: 'emailCampaigns', url: '/dashboard/site/email-campaigns', icon: 'mail' },
          // Shown on the website by the LevelUp tag; no code change on the site.
          { title: 'campaigns', url: '/dashboard/site/campaigns', icon: 'speakerphone' },
          { title: 'promoCodes', url: '/dashboard/site/promo-codes', icon: 'discount' },
          { title: 'seo', url: '/dashboard/site/seo', icon: 'trendingUp' }
        ]
      },
      {
        title: 'siteSettingsHub',
        url: '#',
        icon: 'settings',
        isActive: false,
        access: { requireWebsite: true },
        items: [
          { title: 'general', url: '/dashboard/site/settings', icon: 'settings' },
          { title: 'capabilities', url: '/dashboard/site/capabilities', icon: 'apps' },
          { title: 'connect', url: '/dashboard/site/connect', icon: 'plug' },
          { title: 'health', url: '/dashboard/site/health', icon: 'activity' },
          { title: 'siteConfig', url: '/dashboard/site/site-config', icon: 'adjustments' },
          { title: 'developers', url: '/dashboard/site/developers', icon: 'code' },
          // Who in the team changed what (owners and admins; the database checks).
          {
            title: 'activity',
            url: '/dashboard/site/activity',
            icon: 'notes',
            access: { role: 'admin' }
          }
        ]
      }
    ]
  },
  ...SHARED_GROUPS
];

/**
 * The previous, flat menu (one line per page), kept for people who prefer it
 * (Profile > Menu layout). Only the AI entries are grouped, in the Dona section.
 */
export const classicNavGroups: NavGroup[] = [
  {
    label: 'mySite',
    items: [
      {
        title: 'siteOverview',
        url: '/dashboard/site',
        icon: 'dashboard',
        isActive: false,
        shortcut: ['s', 's'],
        items: [],
        access: { requireWebsite: true }
      },
      {
        title: 'capabilities',
        url: '/dashboard/site/capabilities',
        icon: 'apps',
        isActive: false,
        items: [],
        access: { requireWebsite: true }
      },
      {
        title: 'analytics',
        url: '/dashboard/site/analytics',
        icon: 'chartLine',
        isActive: false,
        shortcut: ['a', 'a'],
        items: [],
        access: { requireWebsite: true }
      },
      {
        title: 'payments',
        url: '/dashboard/site/payments',
        icon: 'creditCard',
        isActive: false,
        shortcut: ['p', 'p'],
        items: [],
        access: { requireWebsite: true, feature: 'payments', data: 'payments' }
      },
      {
        title: 'clientPortal',
        url: '/dashboard/site/client-portal',
        icon: 'lock',
        isActive: false,
        items: [],
        access: { requireWebsite: true, role: 'editor', feature: 'client_portal' }
      },
      {
        title: 'appointments',
        url: '/dashboard/site/appointments',
        icon: 'calendar',
        isActive: false,
        items: [],
        access: { requireWebsite: true, feature: 'bookings', data: 'appointments' }
      },
      {
        title: 'waitlist',
        url: '/dashboard/site/waitlist',
        icon: 'hourglass',
        isActive: false,
        items: [],
        access: { requireWebsite: true, feature: 'waitlist', data: 'waitlist' }
      },
      {
        title: 'projectRequests',
        url: '/dashboard/site/project-requests',
        icon: 'briefcase',
        isActive: false,
        items: [],
        access: { requireWebsite: true, feature: 'project_requests' }
      },
      {
        title: 'requests',
        url: '/dashboard/site/requests',
        icon: 'inbox',
        isActive: false,
        shortcut: ['f', 'f'],
        items: [],
        access: { requireWebsite: true }
      },
      {
        title: 'content',
        url: '#',
        icon: 'listDetails',
        isActive: true,
        access: { requireWebsite: true },
        items: [
          {
            title: 'services',
            url: '/dashboard/site/services',
            icon: 'scissors',
            access: { feature: 'services', data: 'services' }
          },
          {
            title: 'team',
            url: '/dashboard/site/team',
            icon: 'teams',
            access: { feature: 'team', data: 'team' }
          },
          {
            title: 'gallery',
            url: '/dashboard/site/gallery',
            icon: 'photo',
            access: { feature: 'gallery', data: 'gallery' }
          },
          {
            title: 'reviews',
            url: '/dashboard/site/reviews',
            icon: 'star',
            access: { feature: 'reviews', data: 'reviews' }
          },
          {
            title: 'announcements',
            url: '/dashboard/site/announcements',
            icon: 'speakerphone',
            access: { feature: ['announcements', 'promotions', 'blog'], data: 'announcements' }
          },
          { title: 'faq', url: '/dashboard/site/faq', icon: 'help' },
          {
            title: 'showcaseTemplates',
            url: '/dashboard/site/templates',
            icon: 'template',
            access: { feature: 'showcase_cms', data: 'templates' }
          },
          {
            title: 'showcaseCaseStudies',
            url: '/dashboard/site/case-studies',
            icon: 'briefcase',
            access: { feature: 'showcase_cms', data: 'case-studies' }
          },
          {
            title: 'showcaseSections',
            url: '/dashboard/site/page-sections',
            icon: 'layoutRows',
            access: { feature: 'showcase_cms', data: 'page-sections' }
          }
        ]
      },
      {
        title: 'forms',
        url: '/dashboard/site/forms',
        icon: 'forms',
        isActive: false,
        items: [],
        // Forms LevelUp hosts for the site (built here, answers in Requests).
        access: { requireWebsite: true }
      },
      {
        title: 'emailCampaigns',
        url: '/dashboard/site/email-campaigns',
        icon: 'mail',
        isActive: false,
        items: [],
        // Contacts are visible to every member (masked for viewers); editors draft,
        // owners and admins send. The database enforces each role.
        access: { requireWebsite: true }
      },
      {
        // Shown on the website by the LevelUp tag; no code change on the site.
        title: 'marketing',
        url: '#',
        icon: 'speakerphone',
        isActive: false,
        access: { requireWebsite: true },
        items: [
          { title: 'campaigns', url: '/dashboard/site/campaigns', icon: 'speakerphone' },
          { title: 'promoCodes', url: '/dashboard/site/promo-codes', icon: 'discount' },
          { title: 'siteConfig', url: '/dashboard/site/site-config', icon: 'adjustments' }
        ]
      },
      DONA_SECTION,
      {
        title: 'media',
        url: '/dashboard/site/media',
        icon: 'photo',
        isActive: false,
        items: [],
        access: { requireWebsite: true }
      },
      {
        title: 'seo',
        url: '/dashboard/site/seo',
        icon: 'trendingUp',
        isActive: false,
        items: [],
        access: { requireWebsite: true }
      },
      {
        title: 'health',
        url: '/dashboard/site/health',
        icon: 'activity',
        isActive: false,
        items: [],
        access: { requireWebsite: true }
      },
      {
        title: 'connect',
        url: '/dashboard/site/connect',
        icon: 'plug',
        isActive: false,
        items: [],
        access: { requireWebsite: true }
      },
      {
        title: 'developers',
        url: '/dashboard/site/developers',
        icon: 'code',
        isActive: false,
        items: [],
        access: { requireWebsite: true }
      },
      {
        title: 'activity',
        url: '/dashboard/site/activity',
        icon: 'activity',
        isActive: false,
        items: [],
        // Who in the team changed what (owners and admins; the database checks).
        access: { requireWebsite: true, role: 'admin' }
      },
      {
        title: 'siteSettings',
        url: '/dashboard/site/settings',
        icon: 'settings',
        isActive: false,
        items: [],
        access: { requireWebsite: true }
      }
    ]
  },
  ...SHARED_GROUPS
];
