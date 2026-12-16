# Records for Partitia::Ui::List's tests, in a SQLite database of their own under tmp/ (the
# dummy's databases are partitia-tenanted's, and its tests drop every connection): people own items; an item has a title, a
# status, a due day and when it was made.
module ListRecords
  class Record < ActiveRecord::Base
    self.abstract_class = true
    establish_connection(adapter: "sqlite3", database: Rails.root.join("tmp/list_records.sqlite3").to_s)
  end

  class Person < Record
    self.table_name = "people"
    def name = self[:name]
  end

  class Item < Record
    self.table_name = "items"
    enum :status, { open: 0, done: 1 }
    belongs_to :owner, polymorphic: true, optional: true
    scope :titled, ->(term) { where("title LIKE ?", "%#{sanitize_sql_like(term)}%") }
  end

  def self.schema!
    Record.connection.create_table(:people, force: true) { |t| t.string :name }
    Record.connection.create_table(:items, force: true) do |t|
      t.string :title
      t.string :body
      t.integer :status, default: 0
      t.date :due_on
      t.references :owner, polymorphic: true
      t.timestamps
    end
  end
end
