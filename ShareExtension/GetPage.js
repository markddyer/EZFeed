// E14: Safari runs this in the page when the owner taps Share > EZFeed. It hands the link and the page as Safari
// shows it to the share extension. It reads only; it changes nothing on the page.
var GetPage = function() {};

GetPage.prototype = {
    run: function(parameters) {
        parameters.completionFunction({
            "link": document.URL,
            "html": document.documentElement.outerHTML
        });
    },
    finalize: function(parameters) {}
};

var ExtensionPreprocessingJS = new GetPage();
