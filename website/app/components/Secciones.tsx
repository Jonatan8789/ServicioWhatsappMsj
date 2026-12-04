import Image from "next/image";
import Link from "next/link";
import { SeccionSitio } from "@/lib/types";
import Ola from "./Ola";
import Reveal from "./Reveal";

const SECCIONES_POR_DEFECTO: SeccionSitio[] = [
  {
    id: "natatorio",
    titulo: "Natatorio",
    descripcion:
      "Andariveles para nado libre, escuela de natación y rehabilitación, con control sanitario al día. Reservá tu turno desde la app de socios.",
    detalleTexto: "",
    imagenUrl: "",
    orden: 1,
    activa: true,
  },
  {
    id: "padel",
    titulo: "Pádel",
    descripcion:
      "Canchas de cristal y de muro, turnos online y modo Partido Abierto para sumarte con otros socios y dividir el pago de la cancha.",
    detalleTexto: "",
    imagenUrl: "",
    orden: 2,
    activa: true,
  },
  {
    id: "gimnasio",
    titulo: "Gimnasio",
    descripcion:
      "Rutinas personalizadas armadas por nuestros profesores y clases grupales con cupo — si está completo, entrás a la lista de espera.",
    detalleTexto: "",
    imagenUrl: "",
    orden: 3,
    activa: true,
  },
  {
    id: "buffet",
    titulo: "Buffet",
    descripcion:
      "Para recargar energías después de entrenar: menú del día, snacks y bebidas, con pago en caja o a cuenta corriente.",
    detalleTexto: "",
    imagenUrl: "",
    orden: 4,
    activa: true,
  },
];

// Bloques editoriales a pantalla completa en vez de un grid de tarjetas
// iguales: foto grande (o, si el club todavía no cargó ninguna, un panel
// con el número de orden como marca de agua) alternando lado con el texto.
export default function Secciones({ secciones }: { secciones: SeccionSitio[] }) {
  const lista = secciones.length > 0 ? secciones : SECCIONES_POR_DEFECTO;

  return (
    <section className="bg-oqua-white py-20">
      <div className="mx-auto max-w-6xl px-6">
        <Reveal>
          <p className="text-center text-xs font-bold uppercase tracking-[0.35em] text-oqua-accent-dark">
            Nuestras áreas
          </p>
          <h2 className="mt-3 text-center text-3xl font-extrabold uppercase tracking-tight text-oqua-ink sm:text-4xl">
            Todo lo que necesitás, en un solo club
          </h2>
        </Reveal>

        <div className="mt-14 flex flex-col gap-10 sm:gap-14">
          {lista.map((s, i) => {
            const numero = String(i + 1).padStart(2, "0");
            const invertido = i % 2 === 1;
            return (
              <Reveal key={s.id} delay={Math.min(i, 3) * 80}>
                <article
                  id={s.id}
                  className="grid scroll-mt-24 overflow-hidden rounded-[2rem] shadow-xl shadow-oqua-ink/10 lg:grid-cols-2"
                >
                  <div
                    className={`relative min-h-[240px] lg:min-h-[380px] ${
                      invertido ? "lg:order-2" : ""
                    }`}
                  >
                    {s.imagenUrl ? (
                      <Image
                        src={s.imagenUrl}
                        alt={s.titulo}
                        fill
                        className="object-cover transition duration-700 hover:scale-105"
                      />
                    ) : (
                      <div className="flex h-full w-full items-center justify-center overflow-hidden bg-gradient-to-br from-oqua-ink via-oqua-ink-light to-oqua-ink-soft">
                        <span className="select-none text-[8rem] font-black leading-none text-white/10 sm:text-[11rem]">
                          {numero}
                        </span>
                      </div>
                    )}
                  </div>

                  <div className="flex flex-col justify-center gap-4 bg-oqua-mist p-8 sm:p-12">
                    <span className="text-sm font-black tracking-widest text-oqua-accent-dark">
                      {numero}
                    </span>
                    <h3 className="text-2xl font-extrabold uppercase tracking-tight text-oqua-ink sm:text-3xl">
                      {s.titulo}
                    </h3>
                    <p className="text-oqua-ink-soft">{s.descripcion}</p>
                    <Link
                      href={`/secciones/${s.id}`}
                      prefetch={false}
                      className="group mt-2 inline-flex w-fit items-center gap-2 text-sm font-bold text-oqua-ink"
                    >
                      Conocé más
                      <span className="transition group-hover:translate-x-1.5">
                        →
                      </span>
                    </Link>
                  </div>
                </article>
              </Reveal>
            );
          })}
        </div>
      </div>
      <Ola className="text-oqua-mist" />
    </section>
  );
}
