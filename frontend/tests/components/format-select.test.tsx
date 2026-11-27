import { fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { FormatSelect, type FormatOption } from '@/features/converter/components/format-select';

const OPTIONS: FormatOption[] = [
  { value: 'docx', maxSizeMb: 15 },
  { value: 'pdf' },
  { value: 'png', disabled: true, disabledReason: 'Not supported for DOCX' },
];

describe('FormatSelect', () => {
  it('filters options, shows empty search state with Clear search, and selects via keyboard', () => {
    const onChange = vi.fn();
    render(
      <FormatSelect
        label="Convert to"
        value=""
        options={OPTIONS}
        onChange={onChange}
      />,
    );

    fireEvent.click(screen.getByRole('combobox'));

    expect(screen.getByText('Not supported for DOCX')).toBeInTheDocument();
    const disabledOpt = screen.getByRole('option', { name: /PNG/i });
    expect(disabledOpt).toBeDisabled();

    const searchInput = screen.getByLabelText('Search Convert to format');
    fireEvent.change(searchInput, { target: { value: 'xyz' } });
    expect(screen.getByText(/No format matches/i)).toBeInTheDocument();

    fireEvent.click(screen.getByRole('button', { name: 'Clear search' }));
    fireEvent.change(searchInput, { target: { value: 'pd' } });
    fireEvent.keyDown(searchInput, { key: 'Enter' });

    expect(onChange).toHaveBeenCalledWith('pdf');
  });

  it('shows loading skeleton and error retry states', () => {
    const onRetry = vi.fn();
    const { rerender } = render(
      <FormatSelect label="From" value="" options={[]} loading onChange={vi.fn()} />,
    );

    fireEvent.click(screen.getByRole('combobox'));
    expect(screen.getByLabelText('Loading formats')).toBeInTheDocument();

    rerender(
      <FormatSelect
        label="From"
        value=""
        options={[]}
        error
        onRetry={onRetry}
        onChange={vi.fn()}
      />,
    );
    expect(screen.getByText('Could not load format list.')).toBeInTheDocument();
    fireEvent.click(screen.getByRole('button', { name: 'Retry' }));
    expect(onRetry).toHaveBeenCalledTimes(1);
  });
});
