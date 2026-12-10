// @vitest-environment jsdom

import { describe, expect, it, vi } from 'vitest';

const posthog = vi.hoisted(() => ({
  init: vi.fn(),
  register: vi.fn(),
  debug: vi.fn(),
  capture: vi.fn(),
}));

vi.mock('posthog-js', () => ({ default: posthog }));

import { dropNoiseExceptions } from './analytics';

describe('dropNoiseExceptions', () => {
  const exception = (value: string) =>
    ({
      event: '$exception',
      properties: { $exception_list: [{ type: 'Error', value }] },
    }) as unknown as Parameters<typeof dropNoiseExceptions>[0];

  it("drops Microsoft's link scanner rejections", () => {
    const event = exception(
      'Non-Error promise rejection captured with value: Object Not Found Matching Id:2, MethodName:update, ParamCount:4'
    );
    expect(dropNoiseExceptions(event)).toBeNull();
  });

  it('keeps real errors', () => {
    const event = exception("Cannot read properties of undefined (reading 'id')");
    expect(dropNoiseExceptions(event)).toBe(event);
  });
});
