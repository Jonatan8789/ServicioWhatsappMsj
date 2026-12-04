import { SitioConfig, STATS_CONFIG } from "@/lib/types";
import Ola from "./Ola";
import Reveal from "./Reveal";

// Franja de números fuertes (socios, canchas, años, clases) — sólo se
// muestra si el club cargó al menos un valor real desde el admin. Nunca
// inventamos cifras de marketing acá.
export default function StatsStrip({ config }: { config: SitioConfig }) {
  const datos = STATS_CONFIG.map((s) => ({
    ...s,
    valor: (config[s.key] as string) || "",
  })).filter((s) => s.valor);

  if (datos.length === 0) return null;

  return (
    <section className="bg-oqua-ink">
      <Reveal className="mx-auto grid max-w-6xl grid-cols-2 gap-8 px-6 py-14 sm:grid-cols-4">
        {datos.map((s) => (
          <div key={s.key} className="text-center">
            <p className="text-4xl font-extrabold text-oqua-accent sm:text-5xl">
              {s.valor}
            </p>
            <p className="mt-2 text-xs font-semibold uppercase tracking-widest text-white/70">
              {s.label}
            </p>
          </div>
        ))}
      </Reveal>
      <Ola className="text-oqua-white" />
    </section>
  );
}
