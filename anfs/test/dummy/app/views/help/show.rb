# What this app is: anfs's records through partitia-anfs, where each page's data comes from, what
# the grant allows
class Views::Help::Show < Views::Page
  PAGES = [
    [ "Organisations", "/organizations", "wsm list, grouped by the first part of a space's name" ],
    [ "Home", "/<org>", "the root space: what waits on you, its questions, its spaces, its latest reports" ],
    [ "Spaces", "/<org>/spaces", "the spaces under it (wsm)" ],
    [ "Items", "/<org>/items", "dsm item list: filters by state, kind, unit, who it waits on; sortable" ],
    [ "An item", "/<org>/items/<id>", "dsm item show: its body, its questions (dsm question)" ],
    [ "Questions", "/<org>/questions", "dsm question: open, discuss, answered, withdrawn" ],
    [ "Documents", "/<org>/documents", "dsm document: ADRs (Decisions), guides, notes, research, reviews" ],
    [ "Reports", "/<org>/reports", "the documents of kind report, written by the report routines" ],
    [ "A sub-space", "/<org>/<space>/…", "the same pages for anfs/marketing at /anfs/marketing/items" ]
  ].freeze

  def initialize(grant:, writable:)
    @grant = grant
    @writable = writable
  end

  def page_title = "Help"

  def view_template
    header("Help", description: "anfs console shows the anfs on this machine through its toolkit API, as anfs's own ui lays it out.")
    div(class: "grid gap-6 lg:grid-cols-[minmax(0,1fr)_20rem]") do
      Card do
        CardHeader { CardTitle(class: "text-base") { "Pages" } }
        CardContent do
          Table(class: "text-sm") do
            TableBody do
              PAGES.each do |name, path, what|
                TableRow do
                  TableCell(class: "font-medium") { name }
                  TableCell(class: "hidden font-mono text-xs text-muted-foreground sm:table-cell") { path }
                  TableCell(class: "text-muted-foreground") { what }
                end
              end
            end
          end
        end
      end
      div(class: "space-y-4") do
        Card do
          CardHeader { CardTitle(class: "text-base") { "Grant: #{@grant}" } }
          CardContent(class: "space-y-2 text-sm text-muted-foreground") do
            p { @writable ? "This app may change anfs's records: answer questions, set an item's state, make an organisation." : "This app only reads. Answering, changing a state and making an organisation are shown, disabled." }
            p { plain "Set in "; code(class: "font-mono text-xs") { "config/partitia_anfs.yml" }; plain " (grant, and the write token for write)." }
          end
        end
        Card do
          CardHeader { CardTitle(class: "text-base") { "Where it comes from" } }
          CardContent(class: "space-y-2 text-sm text-muted-foreground") do
            p { "partitia-anfs (cnfs) over anfs-model and anfs-sdk: one kept connection to anfsd's toolkit API on this machine. Nothing is stored here; a list is kept 20 seconds in memory." }
            p { "When anfs does not answer, each page says so (503)." }
          end
        end
      end
    end
  end
end
