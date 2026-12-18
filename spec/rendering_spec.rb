require 'spec_helper'
require 'open3'

describe Avatarly do
  def pixels(blob)
    image = Magick::Image.from_blob(blob).first
    image.export_pixels(0, 0, image.columns, image.rows, 'RGBA')
  ensure
    image&.destroy!
  end

  it 'renders the same pixels on a palette canvas as on the original RVG canvas' do
    # The lowercase hex value is the same color, outside the built-in palette.
    palette = described_class.generate_avatar('Ada Lovelace', background_color: '#C91F37', size: '264')
    custom = described_class.generate_avatar('Ada Lovelace', background_color: '#c91f37', size: '264')
    expect(pixels(palette)).to eq(pixels(custom))
  end

  it 'keeps RVG compositing for custom translucent backgrounds' do
    color = '#FF009980'
    reference = Magick::RVG.new(32, 32).viewbox(0, 0, 32, 32) do |canvas|
      canvas.background_fill = color
    end.draw
    reference.format = 'png'
    expect(pixels(described_class.generate_avatar(nil, background_color: color))).to eq(pixels(reference.to_blob))
  ensure
    reference&.destroy!
  end

  it 'loads UnicodeUtils only for an explicit language in a fresh process' do
    output, status = Open3.capture2e(RbConfig.ruby, '-I', described_class.lib, '-e', <<~'RUBY')
      require 'avatarly'
      Avatarly.generate_avatar('Ada Lovelace')
      abort 'unexpected UnicodeUtils load' if defined?(UnicodeUtils)
      Avatarly.generate_avatar('istanbul', lang: :tr)
      abort 'missing UnicodeUtils' unless defined?(UnicodeUtils)
    RUBY
    expect(status).to be_success, output
  end

  it 'uses language-specific capitalization when requested' do
    expect(described_class).to receive(:draw_text).with(anything, 'İI', anything).and_call_original
    described_class.generate_avatar('istanbul ışık', lang: :tr)
  end

  it 'releases the canvas after encoding without invalidating the returned image' do
    canvas = Magick::Image.new(32, 32)
    allow(described_class).to receive(:background_image).and_return(canvas)
    blob = described_class.generate_avatar('Alice')
    expect(canvas).to be_destroyed
    expect(pixels(blob).length).to eq(32 * 32 * 4)
  end

  it 'releases the canvas even if encoding fails and propagates the original error' do
    canvas = Magick::Image.new(32, 32)
    allow(described_class).to receive(:background_image).and_return(canvas)
    allow(canvas).to receive(:to_blob).and_raise('encoding failed')
    expect { described_class.generate_avatar('Alice') }.to raise_error('encoding failed')
    expect(canvas).to be_destroyed
  end
end
