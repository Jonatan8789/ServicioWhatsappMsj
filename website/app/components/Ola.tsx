/**
 * Separador de ola reutilizable entre secciones (estilo agua, pedido en el
 * brief de diseño). `className` define el color vía text-color de Tailwind
 * (el SVG usa fill="currentColor") — pasar el color de la sección que
 * empieza DEBAJO de la ola, ya que se superpone sobre el final de la
 * sección anterior.
 */
export default function Ola({
  className = "text-oqua-white",
  flip = false,
}: {
  className?: string;
  flip?: boolean;
}) {
  return (
    <div
      aria-hidden
      className={`relative -mb-px h-10 w-full overflow-hidden sm:h-16 ${className} ${
        flip ? "rotate-180" : ""
      }`}
    >
      <svg
        className="absolute inset-0 h-full w-full"
        viewBox="0 0 1440 100"
        preserveAspectRatio="none"
        fill="currentColor"
      >
        <path d="M0,40 C240,90 480,0 720,30 C960,60 1200,10 1440,45 L1440,100 L0,100 Z" />
      </svg>
    </div>
  );
}
