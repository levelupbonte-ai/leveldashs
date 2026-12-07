import { getTranslations } from 'next-intl/server';
import { Icons } from '@/components/icons';
import { buttonVariants } from '@/components/ui/button';
import { SignOutButton } from './sign-out-button';

const CONTACT = 'contact@levelup-ecosystem.com';

function RequestSummary({
  businessName,
  detail,
  icon
}: {
  businessName: string;
  detail: React.ReactNode;
  icon: React.ReactNode;
}) {
  return (
    <div className='bg-card flex items-center gap-3 rounded-xl border p-4 shadow-xs'>
      <div className='bg-muted text-muted-foreground grid size-10 shrink-0 place-items-center rounded-full'>
        {icon}
      </div>
      <div className='min-w-0 flex-1'>
        <p className='font-semibold break-words'>{businessName}</p>
        <p className='text-muted-foreground text-xs'>{detail}</p>
      </div>
    </div>
  );
}

/** Access request turned down by the LevelUp team. */
export async function RejectedAccountView({
  email,
  businessName
}: {
  email: string;
  businessName: string;
}) {
  const t = await getTranslations('auth.rejected');
  return (
    <div className='space-y-5' role='status'>
      <RequestSummary
        businessName={businessName || t('yourBusiness')}
        detail={<span className='break-all'>{email}</span>}
        icon={<Icons.circleX className='size-5' aria-hidden />}
      />
      <div className='grid gap-2'>
        <a
          href={`mailto:${CONTACT}`}
          className={buttonVariants({ variant: 'default', className: 'w-full' })}
        >
          <Icons.mail className='size-4' aria-hidden />
          {t('contact')}
        </a>
        <SignOutButton className='text-muted-foreground w-full' />
      </div>
    </div>
  );
}
