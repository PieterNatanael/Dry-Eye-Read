// Safari: hands the selected text, or else the page's text, to Just Tell Me.
var GetPageText = function() {};
GetPageText.prototype = {
    run: function(arguments) {
        var selected = window.getSelection ? window.getSelection().toString() : "";
        var text = selected.trim().length > 0 ? selected : (document.body ? document.body.innerText : "");
        arguments.completionFunction({ "text": text, "title": document.title });
    },
    finalize: function(arguments) {}
};
var ExtensionPreprocessingJS = new GetPageText;
