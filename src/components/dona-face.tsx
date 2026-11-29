import { cn } from '@/lib/utils';

/**
 * Dona, the face of LevelUp's AI: an iridescent orb with two eyes. Use it
 * wherever the AI speaks or acts (assistant, summaries, suggestions). Size it
 * with a class (`size-4`, `size-8`…); `active` makes her aura move faster
 * while the AI works.
 */
export function DonaFace({ className, active = false }: { className?: string; active?: boolean }) {
  return (
    <span
      aria-hidden
      data-slot='dona-face'
      className={cn('dona-face', active && 'dona-face-active', className)}
    >
      <span className='dona-face-aura' />
      <span className='dona-face-eyes'>
        <span className='dona-face-eye' />
        <span className='dona-face-eye' />
      </span>
    </span>
  );
}
