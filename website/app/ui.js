export const Btn = ({ href, children, alt, className = "" }) => href
  ? <a className={`btn ${alt ? "alt" : ""} ${className}`} href={href}>{children}</a>
  : <span className={`btn off ${className}`} aria-disabled="true">{children}: Coming soon</span>;
