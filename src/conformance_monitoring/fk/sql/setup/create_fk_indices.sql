SET SEARCH_PATH TO cm_fk_1gb;
-- additional indices on foreign keys
CREATE INDEX ON ocbc.cm_fk_1gb.event_createorder(eco_orderkey);
CREATE INDEX ON ocbc.cm_fk_1gb.event_deliveritems(edi_deliverykey);
CREATE INDEX ON ocbc.cm_fk_1gb.event_pickitem(epi_orderkey, epi_linenumber);
CREATE INDEX ON ocbc.cm_fk_1gb.event_wrapitem(ewi_orderkey, ewi_linenumber);
CREATE INDEX ON ocbc.cm_fk_1gb.lineitem(l_orderkey);
CREATE INDEX ON ocbc.cm_fk_1gb.lineitem(d_deliverykey);