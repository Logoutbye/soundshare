export const Laptop = ({ src, alt }) => (
  <div className="laptop">
    <div className="screen">{src && <img src={src} alt={alt} width={3024} height={1964} />}</div>
    <div className="base" />
  </div>
);
export const Phone = ({ src }) => (
  <div className="phone">{src ? <img src={src} alt="SoundShare on Android" /> : <img className="mark" src="/logo.svg" alt="" />}</div>
);
