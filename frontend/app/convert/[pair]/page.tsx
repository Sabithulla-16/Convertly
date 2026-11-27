import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { Breadcrumbs } from '@/components/breadcrumbs';
import { ConverterWorkspace } from '@/features/converter/components/converter-workspace';
import { RelatedTools } from '@/features/tools/components/related-tools';
import { env } from '@/lib/env';
import { getSupportedPairsForBuild, parsePairSlug } from '@/lib/formats-build';
import { getRelatedTools, TOOLS_CATALOG } from '@/lib/tools';

interface ConvertPairPageProps {
  params: { pair: string };
}

export async function generateStaticParams() {
  const pairs = await getSupportedPairsForBuild();
  return pairs.map((p) => ({ pair: p.pair }));
}

export async function generateMetadata({
  params,
}: ConvertPairPageProps): Promise<Metadata> {
  const parsed = parsePairSlug(params.pair);
  if (!parsed) {
    return { title: 'Converter not found' };
  }

  const src = parsed.source.toUpperCase();
  const tgt = parsed.target.toUpperCase();
  const canonical = `${env.siteUrl}/convert/${params.pair}`;

  return {
    title: `${src} to ${tgt} Converter`,
    description: `Convert ${src} files to ${tgt} online with Convertly. Direct upload, no account required, and automatic 24-hour file deletion.`,
    alternates: { canonical },
  };
}

export default async function ConvertPairPage({ params }: ConvertPairPageProps) {
  const parsed = parsePairSlug(params.pair);
  if (!parsed) {
    notFound();
  }

  const pairs = await getSupportedPairsForBuild();
  const matched = pairs.find((p) => p.pair === params.pair.toLowerCase());
  if (!matched) {
    notFound();
  }

  const src = parsed.source.toUpperCase();
  const tgt = parsed.target.toUpperCase();
  const catalogMatch = TOOLS_CATALOG.find(
    (t) => t.source === parsed.source && t.target === parsed.target,
  );
  const related = getRelatedTools(
    catalogMatch?.id ?? params.pair,
    catalogMatch?.category ?? 'documents',
  );

  const faqs = [
    {
      question: `What is the maximum file size for ${src} to ${tgt}?`,
      answer: `You can upload ${src} files up to ${matched.maxSizeMb} MB for conversion to ${tgt}.`,
    },
    {
      question: 'How long are my converted files stored?',
      answer:
        'Both your uploaded source file and converted output file are automatically deleted after 24 hours.',
    },
    {
      question: 'Do I need an account to convert files?',
      answer: 'No. Convertly runs directly in your browser without registration.',
    },
  ];

  const jsonLd = {
    '@context': 'https://schema.org',
    '@graph': [
      {
        '@type': 'SoftwareApplication',
        name: `Convertly ${src} to ${tgt} Converter`,
        applicationCategory: 'UtilitiesApplication',
        operatingSystem: 'Web',
        url: `${env.siteUrl}/convert/${matched.pair}`,
      },
      {
        '@type': 'FAQPage',
        mainEntity: faqs.map((faq) => ({
          '@type': 'Question',
          name: faq.question,
          acceptedAnswer: {
            '@type': 'Answer',
            text: faq.answer,
          },
        })),
      },
    ],
  };

  const isMultiTargetTool = Boolean(
    catalogMatch?.allowedTargets && catalogMatch.allowedTargets.length > 1,
  );
  const singleFixedSource =
    isMultiTargetTool && catalogMatch?.allowedSources?.length === 1
      ? catalogMatch.allowedSources[0]
      : undefined;

  return (
    <div className="mx-auto max-w-6xl space-y-10 px-4 py-10 sm:px-6 sm:py-12">
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{ __html: JSON.stringify(jsonLd) }}
      />

      <div>
        <Breadcrumbs
          items={[
            { label: 'Home', href: '/' },
            { label: 'Tools', href: '/#tools' },
            { label: `${src} to ${tgt}` },
          ]}
        />

        <div className="max-w-2xl space-y-3">
          <h1 className="font-heading text-3xl font-bold tracking-tight text-text sm:text-4xl">
            Convert {src} to {tgt}
          </h1>
          <p className="text-base text-text-muted">
            Upload your {src} file (max {matched.maxSizeMb} MB) and download the converted {tgt}{' '}
            file. Files are deleted automatically after 24 hours.
            {matched.bestEffort
              ? ' Note: this pair is best-effort and complex layouts may shift slightly.'
              : ''}
          </p>
        </div>
      </div>

      {isMultiTargetTool ? (
        <ConverterWorkspace
          defaultSource={singleFixedSource}
          defaultTarget={parsed.target}
          hideSourceSelector
          allowedSources={catalogMatch?.allowedSources}
          allowedTargets={catalogMatch?.allowedTargets}
        />
      ) : (
        <ConverterWorkspace
          defaultSource={parsed.source}
          defaultTarget={parsed.target}
          hideFormatSelectors
        />
      )}

      <section aria-labelledby="howto-heading" className="grid grid-cols-1 gap-8 md:grid-cols-2">
        <div className="space-y-3">
          <h2 id="howto-heading" className="font-heading text-xl font-bold text-text">
            How to convert {src} to {tgt}
          </h2>
          <ol className="list-decimal space-y-2 pl-5 text-sm leading-relaxed text-text-muted">
            <li>Drop your {src} file into the workspace above or choose it from your device.</li>
            <li>Confirm {tgt} is selected as the target format and adjust options if shown.</li>
            <li>Select Convert file and download your {tgt} once processing finishes.</li>
          </ol>
        </div>

        <div className="space-y-3">
          <h2 className="font-heading text-xl font-bold text-text">Frequently asked questions</h2>
          <dl className="space-y-4">
            {faqs.map((faq) => (
              <div key={faq.question} className="space-y-1">
                <dt className="text-sm font-semibold text-text">{faq.question}</dt>
                <dd className="text-sm text-text-muted">{faq.answer}</dd>
              </div>
            ))}
          </dl>
        </div>
      </section>

      <RelatedTools tools={related} />
    </div>
  );
}
