'use client';

import { useTranslations } from 'next-intl';
import { cn } from '@/lib/utils';
import { DONA_ICON_SVG, DONA_ICONS, type DonaIcon } from '../icons';
import { DONA_ACCENT_HEX, DONA_ACCENTS, donaOnAccent, type DonaAccent } from '../api/types';

/** One icon (static markup from icons.ts, never user content). */
export function DonaIconGlyph({ icon, className }: { icon: DonaIcon; className?: string }) {
  return (
    <svg
      viewBox='0 0 24 24'
      fill='none'
      stroke='currentColor'
      strokeWidth={2}
      strokeLinecap='round'
      strokeLinejoin='round'
      aria-hidden='true'
      className={className}
      dangerouslySetInnerHTML={{ __html: DONA_ICON_SVG[icon] ?? DONA_ICON_SVG.dona }}
    />
  );
}

/** The bubble as visitors see it: the logo, or the icon on the colour. */
export function DonaBubble({
  color,
  icon,
  logo,
  className
}: {
  color: string;
  icon: DonaIcon;
  logo: string | null;
  className?: string;
}) {
  return (
    <span
      aria-hidden='true'
      className={cn(
        'grid size-12 place-items-center overflow-hidden rounded-full shadow-lg',
        className
      )}
      style={{
        background: logo
          ? '#fff'
          : `radial-gradient(circle at 32% 28%, rgba(255,255,255,.55), rgba(255,255,255,0) 45%), ${color}`,
        color: donaOnAccent(color),
        boxShadow: `0 10px 24px -8px ${color}`
      }}
    >
      {logo ? (
        // eslint-disable-next-line @next/next/no-img-element
        <img src={logo} alt='' className='size-full object-cover' />
      ) : (
        <DonaIconGlyph icon={icon} className='size-[45%]' />
      )}
    </span>
  );
}

/** 21 icons as a radio group. */
export function DonaIconPicker({
  value,
  color,
  onChange,
  disabled
}: {
  value: DonaIcon;
  color: string;
  onChange: (icon: DonaIcon) => void;
  disabled?: boolean;
}) {
  const t = useTranslations('dona.look');
  return (
    <div role='radiogroup' aria-label={t('icon')} className='grid grid-cols-7 gap-2'>
      {DONA_ICONS.map((icon) => {
        const on = icon === value;
        return (
          <button
            key={icon}
            type='button'
            role='radio'
            aria-checked={on}
            aria-label={t(`icons.${icon}`)}
            title={t(`icons.${icon}`)}
            disabled={disabled}
            onClick={() => onChange(icon)}
            className={cn(
              'focus-visible:ring-ring grid aspect-square place-items-center rounded-lg border transition-colors focus-visible:ring-2 focus-visible:outline-none disabled:opacity-50',
              on ? 'border-transparent' : 'hover:bg-muted text-muted-foreground'
            )}
            style={on ? { background: color, color: donaOnAccent(color) } : undefined}
          >
            <DonaIconGlyph icon={icon} className='size-5' />
          </button>
        );
      })}
    </div>
  );
}

/** Six presets and one custom colour. */
export function DonaAccentPicker({
  accent,
  hex,
  onChange,
  disabled
}: {
  accent: DonaAccent;
  hex: string;
  onChange: (accent: DonaAccent, hex: string) => void;
  disabled?: boolean;
}) {
  const t = useTranslations('dona');
  const custom = /^#[0-9a-f]{6}$/i.test(hex) ? hex : '#c8a15a';
  return (
    <div
      role='radiogroup'
      aria-label={t('form.accent')}
      className='flex flex-wrap items-center gap-2'
    >
      {DONA_ACCENTS.map((a) => (
        <button
          key={a}
          type='button'
          role='radio'
          aria-checked={accent === a}
          aria-label={t(`accents.${a}`)}
          title={t(`accents.${a}`)}
          disabled={disabled}
          onClick={() => onChange(a, hex)}
          className={cn(
            'ring-offset-background focus-visible:ring-ring size-8 rounded-full focus-visible:ring-2 focus-visible:outline-none',
            accent === a && 'ring-foreground ring-2 ring-offset-2'
          )}
          style={{ background: DONA_ACCENT_HEX[a] }}
        />
      ))}
      <label
        className={cn(
          'ring-offset-background relative flex h-8 cursor-pointer items-center gap-2 rounded-full border pr-3 pl-1 text-sm',
          accent === 'custom' && 'ring-foreground ring-2 ring-offset-2'
        )}
      >
        <span className='size-6 rounded-full border' style={{ background: custom }} />
        {t('accents.custom')}
        <input
          type='color'
          value={custom}
          disabled={disabled}
          onChange={(e) => onChange('custom', e.target.value.toLowerCase())}
          onClick={() => accent !== 'custom' && onChange('custom', custom)}
          className='absolute inset-0 cursor-pointer opacity-0'
          aria-label={t('accents.custom')}
        />
      </label>
    </div>
  );
}
