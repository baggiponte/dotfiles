print "📍 checking xcode tools are installed..."

if ! xcode-select --print-path &>/dev/null; then
	print "🏗️ a popup will appear — click Install, then wait."
	xcode-select --install &>/dev/null

	until xcode-select --print-path &>/dev/null; do
		sleep 10
	done

	print "✔︎ xcode command line tools installed!"

	sudo xcodebuild -license accept
fi
