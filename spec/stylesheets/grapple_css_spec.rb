require 'spec_helper'

describe 'grapple.css' do
	let(:css) { File.read(File.expand_path('../../app/assets/stylesheets/grapple.css', __dir__)) }

	def rules_with(declaration)
		css.gsub(%r{/\*.*?\*/}m, '').scan(/([^{}]+)\{([^}]*)\}/).select { |_, body| body.include?(declaration) }
			.flat_map { |selectors, _| selectors.split(',').map(&:strip) }
	end

	# An identifier without a url renders as a span, which reads as plain text
	it "underlines the identifier only when it is a link" do
		selectors = rules_with('text-decoration: underline').select { |s| s.include?('grapple-identifier__link') }

		expect(selectors).not_to be_empty
		expect(selectors).to all(include('a.grapple-identifier__link'))
	end

	describe "wrapped date range filter" do
		let(:wrapped_rules) do
			css.gsub(%r{/\*.*?\*/}m, '').scan(/([^{}]+)\{([^}]*)\}/).select { |selectors, _| selectors.include?('grapple-range--wrapped') }
		end

		it "moves From and To to their own row" do
			bodies = wrapped_rules.map(&:last).join
			expect(bodies).to include('flex-wrap: wrap')
			expect(bodies).to include('flex: 0 0 100%')
		end

		# jQuery's show() and hide() write inline display on these, and a stylesheet display would win
		it "leaves display on the elements JavaScript shows and hides alone" do
			wrapped_rules.select { |_, body| body.include?('display') }.each do |selectors, _|
				selectors.split(',').each do |selector|
					expect(selector.strip).not_to match(/(\.range-label|\.range-input|\.range-from|\.range-to|\.more-filter-wrapper)\s*\z/)
				end
			end
		end

		it "uses no !important" do
			expect(wrapped_rules.map(&:last).join).not_to include('!important')
		end

		# layoutToolbar also wraps a range too wide for its row on desktop and between 501 and 760px
		it "applies whether or not the filters are stacked" do
			wrapped_rules.each do |selectors, _|
				expect(selectors).not_to include('grapple-toolbar--filters-stacked')
			end
		end

		it "spans its row, with From and To sharing the second row" do
			component = wrapped_rules.find { |selectors, _| selectors.include?('form.search-form > .search-form-component:has(') }
			added = wrapped_rules.find { |selectors, _| selectors.strip.end_with?('.more-filter-wrapper:has(.grapple-range--wrapped)') }
			inputs = wrapped_rules.find { |selectors, _| selectors.include?('> :is(.range-input, .date-picker)') }
			expect(component.last).to include('flex: 1 0 100%')
			expect(added.last).to include('flex: 1 0 100%')
			expect(inputs.last).to include('flex: 1 1 0')
		end
	end

	# Desktop: filters past the search row follow the Actions, so their rows span the toolbar
	describe "desktop toolbar rows" do
		let(:source) { css.gsub(%r{/\*.*?\*/}m, '') }
		let(:form) { '.grapple > .grapple-controls tr.toolbar form.search-form' }

		it "keeps the search form display: contents at every width" do
			expect(media_blocks('(min-width: 761px)')).not_to include(form + ' {')
		end

		let(:toolbar) { '.grapple > .grapple-controls tr.toolbar' }
		let(:added) { "#{toolbar} #more-filters-row > .more-filter-wrapper" }
		let(:component) { "#{form} > .search-form-component" }
		let(:more) { ':has(> [id="more-dropdown"])' }
		let(:clear) { ':has(> .reset-button)' }

		def order_of(selector)
			rule = source.scan(/([^{}]+)\{([^}]*)\}/).find do |selectors, body|
				selectors.split(',').map(&:strip).include?(selector) && body.match?(/(^|[\s;])order:/)
			end
			rule.last[/order: (\d+)/, 1].to_i
		end

		it "orders next-row filters after the Actions" do
			actions = order_of("#{toolbar} > th > .actions")
			next_rows = source.scan(/\.grapple-toolbar__next-row[^{]*\{[^}]*order: (\d+)/).flatten.map(&:to_i)
			expect(next_rows.size).to eq(3)
			expect(next_rows).to all(be > actions)
		end

		# COBRA-11270: a narrower toolbar wraps Clear Filters first, then More Filters, then added filters
		it "orders the added filters after the filters and before More Filters and Clear Filters" do
			expect(order_of(added)).to eq(order_of(component))
			expect(order_of(component + more)).to be > order_of(added)
			expect(order_of(component + clear)).to be > order_of(component + more)
		end

		it "keeps that order on the rows below the search row" do
			next_row = '.grapple-toolbar__next-row'
			expect(order_of(added + next_row)).to eq(order_of(component + next_row))
			expect(order_of(component + next_row + more)).to be > order_of(added + next_row)
			expect(order_of(component + next_row + clear)).to be > order_of(component + next_row + more)
		end

		it "lays the added filters out as toolbar items" do
			row = source.scan(/([^{}]+)\{([^}]*)\}/).find { |selectors, _| selectors.strip == "#{toolbar} #more-filters-row" }
			expect(row.last).to include('display: contents')
			# A pseudo-element of a display: contents row would be a toolbar item too
			expect(source).not_to match(/#more-filters-row::?(before|after)/)
		end

		it "keeps that order when the filters stack" do
			stacked = source.scan(/([^{}]+)\{([^}]*)\}/).select do |selectors, _|
				selectors.include?('grapple-toolbar--filters-stacked') && selectors.match?(/more-filter|more-dropdown|reset-button/)
			end
			expect(stacked).not_to be_empty
			expect(stacked.map(&:last).join).not_to match(/(^|[\s;])order:/)
		end
	end

	# Stacked filters span the toolbar, so a date filter with From/To hidden fills its row too
	describe "stacked date filter without From/To" do
		let(:hidden_range) { 'select:is(.relative-date, .dropdown-with-range) + .range-label[style*="display: none"]' }
		let(:stacked_rules) do
			css.gsub(%r{/\*.*?\*/}m, '').scan(/([^{}]+)\{([^}]*)\}/).select do |selectors, _|
				selectors.include?('grapple-toolbar--filters-stacked') && selectors.include?('display: none')
			end
		end

		it "grows the dropdown to fill the row" do
			selector = '.grapple > .grapple-controls tr.toolbar.grapple-toolbar--filters-stacked .search-form-component ' \
				'.input-group > select:is(.relative-date, .dropdown-with-range):has(+ .range-label[style*="display: none"])'
			bodies = stacked_rules.select { |selectors, _| selectors.strip == selector }.map(&:last).join
			expect(bodies).to include('flex: 1 1 auto')
			expect(bodies).to include('width: auto')
		end

		it "grows an added filter so its X ends the row" do
			bodies = stacked_rules.select { |selectors, _| selectors.include?('#more-filters-row') && selectors.include?(hidden_range) }
				.map(&:last).join
			expect(bodies).to include('flex-grow: 1')
		end

		it "leaves display alone and uses no !important" do
			bodies = stacked_rules.map(&:last).join
			expect(bodies).not_to be_empty
			expect(bodies).not_to match(/(^|[\s;])display:/)
			expect(bodies).not_to include('!important')
		end
	end

	# Contents of every @media block with this condition, comments removed
	def media_blocks(condition)
		source = css.gsub(%r{/\*.*?\*/}m, '')
		blocks = []
		index = 0
		while (start = source.index("@media #{condition}", index))
			open = source.index('{', start)
			depth = 0
			close = open
			source[open..].each_char.with_index do |char, offset|
				depth += 1 if char == '{'
				depth -= 1 if char == '}'
				if depth.zero?
					close = open + offset
					break
				end
			end
			blocks << source[(open + 1)...close]
			index = close
		end
		blocks.join("\n")
	end

	def rule_bodies(source, selector_part)
		source.scan(/([^{}]+)\{([^}]*)\}/).select { |selectors, _| selectors.include?(selector_part) }.map(&:last)
	end

	# Headings and body cells are 14px with a 22px line height at every width, 760px and 360px included
	describe "cell text" do
		let(:source) { css.gsub(%r{/\*.*?\*/}m, '') }
		let(:heading) { '.grapple > .grapple-scroll > table > thead > tr > th' }

		it "is 14px with a 22px line height by default" do
			root = source.scan(/^\.grapple \{[^}]*\}/).find { |body| body.include?('--grapple-cell-line-height') }
			expect(root).to include('--grapple-cell-font-size: 14px;')
			expect(root).to include('--grapple-cell-line-height: 22px;')
		end

		it "stays the same on desktop" do
			desktop = media_blocks('(min-width: 761px)')
			expect(desktop).not_to include('--grapple-cell-font-size')
			expect(desktop).not_to include('--grapple-cell-line-height')
		end

		it "gives the column headings the cell line height" do
			bodies = source.scan(/([^{}]+)\{([^}]*)\}/).select { |selectors, _| selectors.strip == heading }.map(&:last)
			expect(bodies.join).not_to include('line-height')
			expect(source).not_to include('--grapple-heading-line-height')
		end
	end

	# Global Components 206:124 and the Requisitions frames: 47px header, 51px rows. The Shopping Lists
	# 760px frame (652:38705) keeps 12px below 761px too.
	describe "cell padding" do
		let(:root) do
			css.gsub(%r{/\*.*?\*/}m, '').scan(/^\.grapple \{[^}]*\}/).find { |body| body.include?('--grapple-cell-padding') }
		end

		it "is 12px on every side at every width" do
			expect(root).to include('--grapple-cell-padding: 12px;')
			expect(root).to include('--grapple-pinned-padding: 12px;')
			expect(css).not_to include('--grapple-cell-padding: 12px 16px')
		end

		it "keeps 12px above and below the 3-dot and identifier cells at every width" do
			source = css.gsub(%r{/\*.*?\*/}m, '')
			['td.grapple-row-controls', 'td.grapple-identifier-cell'].each do |cell|
				paddings = rule_bodies(source, cell).flat_map { |body| body.scan(/padding:\s*([^;]+);/).flatten }
				expect(paddings).not_to be_empty
				paddings.each { |value| expect(value.split.first).to eq('12px') }
			end
		end
	end

	# The 3-dot cell puts 12px at the left table edge, and the right edge matches it
	it "pads the last column of a row-controls table 12px at every width" do
		selector = '.grapple > .grapple-scroll > table.grapple-has-row-controls > :is(thead, tbody) > tr > ' \
			':is(th, td):last-child'

		expect(rule_bodies(css.gsub(%r{/\*.*?\*/}m, ''), selector).join).to include('padding-right: 12px')
		expect(media_blocks('(min-width: 761px)')).not_to include(selector)
	end

	describe "pinned identifier cell in a row-controls table" do
		let(:source) { css.gsub(%r{/\*.*?\*/}m, '') }
		let(:cell) do
			'.grapple > .grapple-scroll > table.grapple-has-row-controls > :is(thead, tbody) > tr > ' \
				':is(th, td):nth-child(2)'
		end

		# At fractional zoom (110%) a clip-path edge rounds differently from the cell background,
		# so a clipped shadow showed as a 1px line between the 3-dot and the identifier
		it "paints nothing past the cell's left edge" do
			bodies = source.scan(/([^{}]+)\{([^}]*)\}/).select { |selectors, _| selectors.strip == cell }.map(&:last)

			expect(bodies.join).to include('position: sticky')
			expect(bodies.join).not_to include('box-shadow')
			expect(bodies.join).not_to include('clip-path')
		end

		# The clip edge is the cell's right edge, so the shadow never reaches the 3-dot column
		it "draws the shadow from the cell's right edge only" do
			edge = rule_bodies(source, "#{cell}::after").join

			expect(edge).to include('position: absolute')
			expect(edge).to include('pointer-events: none')
			expect(edge).to include('box-shadow: var(--grapple-sticky-shadow)')
			expect(edge).to include('clip-path: inset(0 -6px 0 100%)')
			expect(source).not_to include('--grapple-sticky-edge')
		end
	end

	# Figma Tables 652:38705
	it "shadows the pinned column 2px 0 3px rgba(41, 42, 51, 0.1)" do
		expect(css).to include('--grapple-sticky-shadow: 2px 0 3px rgba(41, 42, 51, 0.1);')
	end

	# A block wrapper puts the 24px toggle in a line box, whose strut made the 3-dot cell 26px tall
	it "keeps the 3-dot menu wrapper out of a line box" do
		bodies = css.gsub(%r{/\*.*?\*/}m, '').scan(/([^{}]+)\{([^}]*)\}/)
			.select { |selectors, _| selectors.strip == '.grapple .grapple-row-menu' }.map(&:last)

		expect(bodies.join).to include('display: flex')
	end

	describe "row-controls table with no checkbox or 3-dot menu in any row" do
		let(:source) { css.gsub(%r{/\*.*?\*/}m, '') }
		let(:collapsed) do
			'.grapple > .grapple-scroll > table.grapple-has-row-controls' \
				':not(:has(> tbody :is(.grapple-row-select, .grapple-row-menu)))'
		end

		it "collapses the controls column so the identifier starts 12px from the table edge" do
			table = source.scan(/([^{}]+)\{([^}]*)\}/).select { |selectors, _| selectors.strip == collapsed }
			expect(table.map(&:last).join).to include('--grapple-controls-width: 0px')
			cell = "#{collapsed} > :is(thead, tbody) > tr > :is(th, td):first-child:not([colspan])"
			expect(rule_bodies(source, cell).join).to include('padding: 0')
			expect(rule_bodies(source, "#{collapsed} .grapple-row-menu-spacer").join).to include('display: none')
		end

		# A hidden cell would shift the <col> widths by one and break the no-results colspan
		it "keeps the controls cell in the layout" do
			rules = source.scan(/([^{}]+)\{([^}]*)\}/).select { |selectors, _| selectors.include?(collapsed) }
			expect(rules).not_to be_empty
			rules.select { |_, body| body.include?('display') }.each do |selectors, _|
				expect(selectors.strip).to end_with('.grapple-row-menu-spacer')
			end
		end
	end

	# Global Components 207:3860: "Select State" in #6d717e until an option is picked
	it "greys an added filter's placeholder until an option is selected" do
		selectors = rules_with('color: var(--grapple-text-subtle)')

		expect(selectors).to include(a_string_matching(
			/\.more-filter-wrapper .*\.ms-options-wrap:not\(\.ms-has-selections\) > button\z/
		))
	end

	# Bootstrap gives the active page link z-index 3, the same as the pinned cell with an open row
	# menu, so the later pagination painted over the menu (COBRA-11294)
	it "keeps the page links' z-index inside the pagination block" do
		source = css.gsub(%r{/\*.*?\*/}m, '')
		bodies = source.scan(/([^{}]+)\{([^}]*)\}/)
			.select { |selectors, _| selectors.split(',').map(&:strip).include?('.grapple > .grapple-pagination') }
			.map(&:last).join

		expect(bodies).to include('isolation: isolate')
	end

	describe "pagination too wide for one row" do
		let(:desktop) { media_blocks('(min-width: 761px)') }

		it "shows the compact list instead of the full one" do
			full = rule_bodies(desktop, '.grapple-pagination--compact .grapple-pagination__pages--full').join
			compact = rule_bodies(desktop, '.grapple-pagination--compact .grapple-pagination__pages--compact').join

			expect(full).to include('display: none')
			expect(compact).to include('display: block')
		end
	end

	# Figma's Previous/Next are text + 10px each side with the stroke inside; the 1px border counts
	it "keeps the desktop Previous and Next text 10px from the button edge, border included" do
		selector = '.pagination > :is(.previous_page, .next_page)'
		paddings = rule_bodies(media_blocks('(min-width: 761px)'), selector)
			.flat_map { |body| body.scan(/padding:\s*([^;]+);/).flatten }

		expect(paddings).to eq(['8px 9px'])
	end

	# Figma rounds the label boxes up (85px and 57px); a minimum keeps longer translations growing
	it "gives the desktop Previous and Next buttons Figma's widths as minimums" do
		desktop = media_blocks('(min-width: 761px)')
		previous = rule_bodies(desktop, '.pagination > .previous_page').join
		next_page = rule_bodies(desktop, '.pagination > .next_page').join

		expect(previous).to include('min-width: 85px')
		expect(next_page).to include('min-width: 57px')
		expect(previous + next_page).not_to match(/(?<!-)width: (85|57)px/)
	end

	# Light theme colors need dark text, which the host supplies through --ui-theme-contrast-color
	it "never paints white text on a theme fill" do
		themed = css.gsub(%r{/\*.*?\*/}m, '').scan(/([^{}]+)\{([^}]*)\}/)
			.select { |_, body| body.match?(/background-color: var\(--grapple-theme(-hover|-pressed)?\)/) }

		expect(themed).not_to be_empty
		themed.each do |selectors, body|
			expect(body).not_to match(/(?<!-)color: #fff/), selectors.strip
		end
		expect(css).to include('--grapple-theme-contrast: var(--ui-theme-contrast-color, #fff)')
	end

	it "lets the host replace the search icon" do
		expect(css).to match(/--grapple-icon-search: var\(--ui-theme-contrast-search-icon, url\(/)
	end

	it "draws the search icon as the 16px Bootstrap Icons glyph used by the host's site header" do
		expect(css[/--grapple-icon-search: [^;]*/]).to include("viewBox='0 0 16 16'", "d='M11.742 10.344")
		expect(css).to include('var(--grapple-icon-search) center / 16px 16px no-repeat')
	end

	it "sizes the date dropdown to the selected option where the browser can't" do
		# Selector lists are kept whole here: the :is() inside them holds a comma
		selectors = css.gsub(%r{/\*.*?\*/}m, '').scan(/([^{}]+)\{([^}]*)\}/)
			.select { |_, body| body.include?('width: var(--grapple-select-fit, auto)') }.map(&:first)

		expect(selectors).not_to be_empty
		expect(selectors).to all(include('select:is(.relative-date, .dropdown-with-range)'))
	end

	# eql.datepickers puts a hidden value input after each date picker, so it is never :last-child
	it "rounds the right corners of a date picker that only a hidden input follows" do
		selector = '.input-group > input.form-control:not(.search-query)' \
			':where(:has(+ input[type="hidden"]:last-child))'
		rounded = rules_with('border-top-right-radius: var(--grapple-radius-sm)')

		expect(rounded).to include(a_string_ending_with(selector))
	end

	describe "toolbar without filters" do
		# Tables without a count keep the toolbar row full width so their Actions stay on the right
		let(:filterless) { 'thead:has(> tr.infobar):not(:has(form.search-form))' }
		let(:rules) do
			css.gsub(%r{/\*.*?\*/}m, '').scan(/([^{}]+)\{([^}]*)\}/).select { |selectors, _| selectors.include?(filterless) }
		end

		def body_for(suffix)
			rules.select { |selectors, _| selectors.strip.end_with?(suffix) }.map(&:last).join
		end

		it "puts the count and the Actions on one row" do
			expect(body_for(filterless)).to include('display: flex')
		end

		# The toolbar renders before the infobar, but the count belongs on the left
		it "moves the count before the Actions without the gap that follows a toolbar" do
			count = body_for('tr.infobar')
			expect(count).to include('order: -1')
			expect(count).to include('margin-top: 0')
		end

		it "lets the toolbar row shrink to its Actions" do
			expect(body_for('tr.toolbar')).to include('width: auto')
		end

		it "leaves tables with filters alone and uses no !important" do
			expect(rules).not_to be_empty
			rules.each do |selectors, body|
				expect(selectors).to include(filterless)
				expect(body).not_to include('!important')
			end
		end
	end

	# My Reviews (Figma 652:39140): with only a search field there's nothing for Clear Filters to clear
	describe "search form without filters" do
		let(:search_only) do
			'form.search-form:not(:has(> .search-form-component > :not(.search-query, ' \
				'[id="advanced-search-submit"], .reset-button)))'
		end
		let(:rules) do
			css.gsub(%r{/\*.*?\*/}m, '').scan(/([^{}]+)\{([^}]*)\}/).select { |selectors, _| selectors.include?(search_only) }
		end

		it "hides the Clear Filters wrapper" do
			hidden = rules.select { |selectors, _| selectors.strip.end_with?('> .search-form-component:has(> .reset-button)') }

			expect(hidden.map(&:last).join).to include('display: none')
		end

		# The button keeps its reset params in the DOM and layoutToolbar skips display: none items
		it "hides the wrapper, not the button, and uses no !important" do
			expect(rules).not_to be_empty
			rules.each do |selectors, body|
				expect(selectors.strip).not_to end_with('.reset-button')
				expect(body).not_to include('!important')
			end
		end
	end

	# Figma Tables 198:19921, 447:26909: at 360px the search fills what the Actions leave of its row
	describe "mobile search field" do
		let(:mobile) { media_blocks('(max-width: 500px)') }
		let(:field) { 'form.search-form > :is(.search-form-component:has(> .search-query), .search-query)' }
		let(:fixed_state) { 'tr.toolbar:not(.grapple-toolbar--filters-below, .grapple-toolbar--filters-stacked) ' }
		let(:below_state) { 'tr.toolbar:is(.grapple-toolbar--filters-below, .grapple-toolbar--filters-stacked) ' }

		it "lifts the 200px cap with or without filters" do
			[fixed_state, below_state].each do |state|
				body = rule_bodies(mobile, state + field).join
				expect(body).to include('flex: 1 1 0')
				expect(body).to include('max-width: none')
			end
		end

		it "drops the 8px after the search button so a search-only row reaches the edge" do
			submit = 'form.search-form > :is(.search-form-component:has(> [id="advanced-search-submit"]), input[type="submit"])'
			expect(rule_bodies(mobile, fixed_state + submit).join).to include('margin-right: 0')
		end

		it "keeps the 200px field above 500px" do
			expect(rule_bodies(css.gsub(%r{/\*.*?\*/}m, '').sub(mobile, ''), fixed_state + field).join)
				.to include('flex: 0 0 200px')
		end
	end

	describe "no-results message" do
		let(:source) { css.gsub(%r{/\*.*?\*/}m, '') }
		let(:message) { 'td.no-results-message > .grapple-no-results' }

		# 100cqi resolves against the scroll box only when it is a size container
		it "makes the scroll box of an empty table a size container" do
			bodies = rule_bodies(source, '.grapple-scroll:has(> table > tfoot > tr > td.no-results-message)')
			expect(bodies.join).to include('container-type: inline-size')
		end

		it "never makes the scroll box of a non-empty table a size container" do
			rules = source.scan(/([^{}]+)\{([^}]*)\}/).select { |_, body| body.include?('container-type') }
			expect(rules.map(&:first)).to all(include('no-results-message'))
		end

		it "spans the visible width and stays put while the columns scroll" do
			body = rule_bodies(source, message).join
			expect(body).to include('position: sticky')
			expect(body).to include('left: 0')
			expect(body).to include('width: 100cqi')
			expect(body).to include('box-sizing: border-box')
		end

		it "keeps 16px between the message and the table border" do
			expect(rule_bodies(source, message).join).to include('padding: 0 16px')
			cell = source.scan(/([^{}]+)\{([^}]*)\}/).find { |selectors, _| selectors.strip.end_with?('td.no-results-message') }
			expect(cell.last).to include('padding: 64px 0 16px')
		end

		it "moves a sentence that doesn't fit to its own line" do
			expect(rule_bodies(source, '.grapple-no-results__sentence').join).to include('display: inline-block')
		end
	end

	# Browsers reject a :has() nested inside another :has() and drop the whole rule
	it "never nests :has() inside :has()" do
		selectors = css.gsub(%r{/\*.*?\*/}m, '').scan(/([^{}]+)\{/).flatten
		nested = selectors.select do |selector|
			stack = []
			selector.scan(/:has\(|\(|\)/).any? do |token|
				next stack.pop && false if token == ')'
				nested_has = token == ':has(' && stack.include?(:has)
				stack << (token == ':has(' ? :has : :paren)
				nested_has
			end
		end

		expect(nested.map(&:strip)).to be_empty
	end
end
