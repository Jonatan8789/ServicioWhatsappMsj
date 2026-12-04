import Image from "next/image";
import { SitioConfig } from "@/lib/types";
import DisponibilidadPadel from "./DisponibilidadPadel";
import Ola from "./Ola";

export default function Hero({
  config,
  olaFinal = true,
}: {
  config: SitioConfig;
  /** false cuando debajo viene otra sección oscura (StatsStrip) — en ese
   * caso la ola de transición la pone esa sección, no el Hero. */
  olaFinal?: boolean;
}) {
  const tieneFondo = Boolean(config.heroVideoUrl || config.heroImagenUrl);

  return (
    <section
      id="inicio"
      className="relative overflow-hidden bg-gradient-to-br from-oqua-ink via-oqua-ink-light to-oqua-ink-soft"
    >
      {/* Fondo real (foto o video) cargado por el club desde el admin. Si
          todavía no cargaron nada, queda el degradé de marca de siempre —
          nunca un hueco en blanco. */}
      {config.heroVideoUrl ? (
        <video
          className="absolute inset-0 h-full w-full object-cover"
          src={config.heroVideoUrl}
          poster={config.heroImagenUrl || undefined}
          autoPlay
          muted
          loop
          playsInline
        />
      ) : config.heroImagenUrl ? (
        <Image
          src={config.heroImagenUrl}
          alt=""
          fill
          priority
          className="object-cover"
        />
      ) : null}
      {tieneFondo && (
        <div className="absolute inset-0 bg-gradient-to-b from-oqua-ink/80 via-oqua-ink/70 to-oqua-ink/90" />
      )}

      {/* Resplandor detrás del logo, apenas perceptible */}
      <div
        aria-hidden
        className="oqua-brillo pointer-events-none absolute left-1/2 top-24 h-64 w-64 -translate-x-1/2 rounded-full bg-oqua-accent/30 blur-3xl"
      />

      <div className="relative mx-auto flex max-w-6xl flex-col items-center gap-8 px-6 py-24 text-center sm:py-32">
        <Image
          src="/logo-oqua.png"
          alt="OQUA Club Deportivo"
          width={150}
          height={150}
          priority
          className="oqua-animar-entrada rounded-2xl shadow-2xl"
        />
        <div className="oqua-animar-entrada" style={{ animationDelay: "120ms" }}>
          <p className="mb-3 text-xs font-bold uppercase tracking-[0.35em] text-oqua-accent">
            Natación · Pádel · Gimnasio · Buffet
          </p>
          <h1 className="text-4xl font-extrabold uppercase tracking-tight text-white sm:text-6xl lg:text-7xl">
            {config.heroTitulo}
          </h1>
          <p className="mx-auto mt-5 max-w-2xl text-lg text-white/80 sm:text-xl">
            {config.heroSubtitulo}
          </p>
        </div>
        <div
          className="oqua-animar-entrada flex flex-wrap items-center justify-center gap-4"
          style={{ animationDelay: "240ms" }}
        >
          <a
            href="#asociarme"
            className="rounded-full bg-oqua-accent px-8 py-3.5 text-base font-bold text-oqua-ink shadow-lg shadow-oqua-accent/30 transition hover:scale-105 hover:bg-oqua-accent-dark"
          >
            Quiero ser socio
          </a>
          <a
            href="#natatorio"
            className="rounded-full border-2 border-white/40 px-8 py-3.5 text-base font-semibold text-white transition hover:border-white hover:bg-white/10"
          >
            Conocé el club
          </a>
        </div>
        <div
          className="oqua-animar-entrada"
          style={{ animationDelay: "320ms" }}
        >
          <DisponibilidadPadel />
        </div>
      </div>

      {olaFinal && <Ola className="text-oqua-white" />}
    </section>
  );
}
