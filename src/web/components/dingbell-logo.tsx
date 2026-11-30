import type { SVGProps } from 'react';

const logoPath = 'M32 19 14 6Q11.5 4.5 10.5 8L9.5 21C7 30 7.5 39.5 11 46C15.5 53 23 57.5 32 57.5C41 57.5 48.5 53 53 46C56.5 39.5 57 30 54.5 21L53.5 8Q52.5 4.5 50 6L32 19ZM22 28Q20 28 20 30V40Q20 42 22 42H26Q28 42 28 40V30Q28 28 26 28H22ZM38 28Q36 28 36 30V40Q36 42 38 42H42Q44 42 44 40V30Q44 28 42 28H38Z';

/**
 * Minimal DingBell cat mark. Keep the geometry in sync with
 * public/dingbell-logo.svg and desktop/assets/logo.svg. The eye cutouts and
 * surrounding canvas are transparent, so the mark works on light and dark UI.
 */
export function DingBellLogo({ className, ...props }: SVGProps<SVGSVGElement>) {
  return (
    <svg
      viewBox="0 0 64 64"
      className={className}
      role="img"
      aria-label="DingBell"
      xmlns="http://www.w3.org/2000/svg"
      {...props}
    >
      <path d={logoPath} fill="var(--brand-mark, #E56B1F)" fillRule="evenodd" />
    </svg>
  );
}
