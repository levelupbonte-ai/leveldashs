'use client';

import { useSyncExternalStore } from 'react';
import { classicNavGroups, navGroups } from '@/config/nav-config';

/** Sidebar layout: the grouped menu (default) or the previous flat one. */
export type NavLayout = 'grouped' | 'classic';

const KEY = 'lu-nav-layout';
const EVENT = 'lu-nav-layout';

function read(): NavLayout {
  try {
    return window.localStorage.getItem(KEY) === 'classic' ? 'classic' : 'grouped';
  } catch {
    return 'grouped';
  }
}

function subscribe(onChange: () => void) {
  window.addEventListener(EVENT, onChange);
  window.addEventListener('storage', onChange);
  return () => {
    window.removeEventListener(EVENT, onChange);
    window.removeEventListener('storage', onChange);
  };
}

/** The person's menu layout, saved on this browser (a display choice, nothing private). */
export function useNavLayout(): [NavLayout, (layout: NavLayout) => void] {
  const layout = useSyncExternalStore(subscribe, read, () => 'grouped' as NavLayout);
  const set = (next: NavLayout) => {
    try {
      window.localStorage.setItem(KEY, next);
    } catch {
      // Private mode: the choice lasts until the tab closes.
    }
    window.dispatchEvent(new Event(EVENT));
  };
  return [layout, set];
}

/** The sidebar groups for the chosen layout. */
export function useLayoutNavGroups() {
  const [layout] = useNavLayout();
  return layout === 'classic' ? classicNavGroups : navGroups;
}
